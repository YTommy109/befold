import BefoldKit
import Foundation

/// 描画のために viewer.js へスクリプトを発行する経路。
///
/// 「送るのは変わったときだけ」「送信とミラー確定を同じ同期区間へ」という 2 つの制約が
/// 効くのはこの型の中だけなので、evaluateJavaScript の発行点をここへ集めてある。
@MainActor
final class ViewerScriptDispatcher {
    private unowned let renderer: ViewerRenderer

    init(renderer: ViewerRenderer) {
        self.renderer = renderer
    }

    /// 評価は `ViewerScriptPort.evaluate(_:label:on:)` へ渡す（ログはそちらが残す）。
    /// この経路は既に準備完了のゲートの内側にいるので、保留させずに同期で送る。
    private func evaluate(_ script: String, on surface: any RenderSurface, label: String) {
        renderer.scripts.evaluate(script, label: label, on: surface)
    }

    /// content の埋め込み加工(markdown ローカル画像の data URI 差し替え)を MainActor 外へ逃がす。
    /// MarkdownImageEmbedder は Sendable かつ内部キャッシュが NSLock 保護のため並行呼び出し可。
    /// render()/appendChunk() へ渡す内容と種別を、メインアクター外で組み立てる。
    ///
    /// 戻り値が持つのは JS 呼び出しの引数(type / lang の文字列)で、`FileType` ではない。
    /// 描画済みミラーへ記録する種別は常にリクエスト側の `fileType` になる
    /// (型が別なので取り違えはコンパイルエラーになる。理由は `Renderable`)。
    private func embeddedContent(
        _ content: String, fileType: FileType, filePath: URL?, isSourceMode: Bool, allowsXSLT: Bool
    ) async -> RenderableContent.Renderable {
        let features = renderer.rendererFeatures
        let embedder = renderer.imageEmbedder
        return await withBlockingWork(qos: .userInitiated) {
            RenderableContent.make(
                content, fileType: fileType, filePath: filePath,
                isSourceMode: isSourceMode, allowsXSLT: allowsXSLT,
                embedImages: features.embedImages,
                allowsSiblingFileReads: features.allowsSiblingFileReads, imageEmbedder: embedder
            )
        }
    }

    /// pendingAppend を消費して次チャンクを増分追記する(全文 render しない)。
    /// truncation は updateContent が受け取った現在値をそのまま使う。
    /// chunk が空(チャンク読込エラーのセンチネル)の場合は追記せず、切り詰めバナーだけ更新する。
    /// 画像埋め込み(embeddedContent)は MainActor 外で行うため、完了後に
    /// contentUpdateGeneration が呼び出し時から変わっていないか確認してから
    /// evaluateJavaScript/recordRendered を行う(後続の updateContent に追い越された場合は破棄)。
    func applyAppend(surface: any RenderSurface, request: AppendRequest) async {
        // 追記チャンクも初回描画と同じ加工を通す。markdown をチャンク読み込みの
        // 対象にしたため(Issue #307)、ここを素通しすると 2 チャンク目以降の
        // ローカル画像だけが data URI に差し替わらず画像割れになる。
        // 追記チャンクは文書の断片なので、XSLT 変換にはかけられない
        // (構文として閉じておらず、必ずパースエラーになる)。
        let renderable = await embeddedContent(
            request.chunk, fileType: request.fileType,
            filePath: request.filePath, isSourceMode: request.isSourceMode, allowsXSLT: false
        ).content
        guard request.generation == renderer.contentUpdateGeneration else { return }

        // 送信と recordRendered は同じ同期区間に閉じ込める(applyRender と同じ理由)。
        // ガードより前で送ると、追い越された呼び出しが「JS へは送ったのにミラーは旧値の
        // まま」を残し、次の truncation が旧値と一致したとき再送が飛ぶ(TASK-336・417)。
        // chunk が空(チャンク読込エラーのセンチネル)でも送る。JS は読み込み状態だけを
        // 反映し、空の追記はしない。
        if let script = ViewerBridge.appendChunkScript(
            chunk: renderable, fileType: request.fileType, truncation: request.truncation.snapshot
        ) {
            evaluate(script, on: surface, label: "appendChunk")
        }
        var state = renderer.rendered
        state.contentRevision = request.contentRevision
        state.fileType = request.fileType
        state.filePath = request.filePath
        state.truncation = request.truncation
        renderer.recordRendered(state)
    }

    /// 表示オプションのスナップショットを添えて render を 1 本評価し、描画済みミラーを確定する。
    ///
    /// 画像埋め込み(embeddedContent)は MainActor 外で行うため、完了後に
    /// contentUpdateGeneration が呼び出し時から変わっていないか確認してから
    /// 評価と recordRendered を行う(後続の updateContent に追い越された場合は破棄)。
    /// **render の評価と recordRendered はこの世代ガードより後ろに一続きで並べ、間に
    /// await を挟まないこと。** 確定を送信前へ移すと、await 中に再入した updateContent が
    /// incoming == rendered と判定して描画を握り潰す(TASK-334)。
    /// - Parameter restoreFromPersistedPosition: `isFileOrModeSwitch` 参照。
    func applyRender(
        surface: any RenderSurface, request: RenderRequest, restoreFromPersistedPosition: Bool
    ) async {
        let renderable = await embeddedContent(
            request.content, fileType: request.fileType, filePath: request.filePath,
            isSourceMode: request.isSourceMode, allowsXSLT: !request.truncation.isTruncated
        )
        guard request.generation == renderer.contentUpdateGeneration else { return }
        // 差分は request に含めず、評価の時点の値を読む(ホストが更新のたびに設定する)。
        let diffState = renderer.diffState
        // 表示オプションは変わったかどうかによらず毎回まとめて渡す。送ったかどうかを
        // ミラーで覚えておく必要が無くなり、確定漏れで値を送り損ねる形(TASK-336)が消える。
        // ミラーは「描き直すか」の判定(needsRender / canConsumePendingAppend)にだけ使う。
        // 文書 ID も毎回渡す(viewer.html を読み直して JS の状態が飛んでも次の render で直る)。
        let options = ViewerRenderOptions(
            isSourceMode: request.isSourceMode, showLineNumbers: request.showLineNumbers,
            diff: diffState.text, diffLayout: diffState.layout,
            truncation: request.truncation.snapshot, documentID: request.documentID,
            restoreScroll: restoreFromPersistedPosition ? renderer.scrollPositionToRestore : nil
        )
        guard let script = ViewerBridge.renderScript(
            content: renderable.content, type: renderable.type, lang: renderable.lang, options: options
        ) else { return }
        evaluate(script, on: surface, label: "render")
        renderer.recordRendered(
            RenderedStateMirror(
                contentRevision: request.contentRevision, fileType: request.fileType,
                filePath: request.filePath, documentID: request.documentID, showLineNumbers: request.showLineNumbers,
                isSourceMode: request.isSourceMode, truncation: request.truncation,
                diffState: diffState
            )
        )
    }
}
