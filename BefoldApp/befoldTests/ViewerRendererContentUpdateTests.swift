import BefoldKit
@testable import BefoldRenderKit
import BefoldTestSupport
import Foundation
import Testing

/// updateContent の純粋なミラー更新判定を検証する。同一 revision でも filePath が
/// 変われば再描画対象と判定すること、pendingAppend 消費可否の判定(canConsumePendingAppend)
/// が対象を扱う。描画の競合でミラーが正しく進むことは ViewerRendererRenderRaceTests、
/// JS 側の状態まで読むテストは ViewerRendererContentUpdateIntegrationTests が持つ。
@Suite(testTimeLimit())
struct ViewerRendererContentUpdateTests {
    private static let truncation = ViewerRenderer.TruncationState(isTruncated: false, lineCount: 0, failed: false)

    /// 直接 HTML モードからの復帰では viewer.html を読み直すため JS 側状態が初期化される。
    /// Swift 側のミラーも全フィールドをセットで破棄しないと、次回更新で再注入されず
    /// 状態が 1 周期失われる。判定をフィールドの列挙ではなく空ミラーとの全体比較に
    /// 置いているのは、ミラーへフィールドを足したときにここへの追加だけ漏れるのを
    /// 防ぐため(TASK-320 と同じ形の取りこぼし)。
    @Test("直接HTMLモードからの復帰は描画ミラーを全フィールド破棄する")
    @MainActor
    func directHTMLExitDiscardsEntireMirror() {
        let renderer = ViewerRenderer()
        let surface = ViewerRendererMessageStubs.Surface()
        renderer.surface = surface
        renderer.recordRendered(RenderedStateMirror(
            contentRevision: 3,
            fileType: .markdown,
            filePath: URL(fileURLWithPath: "/tmp/task452-exit.md"),
            showLineNumbers: true,
            isSourceMode: true,
            truncation: ViewerRenderer.TruncationState(isTruncated: true, lineCount: 4, failed: false),
            diffState: DiffState(text: "@@ -1 +1 @@", layout: .sideBySide)
        ))

        renderer.directHTML.exit(surface: surface) {}

        #expect(renderer.rendered == RenderedStateMirror())
    }

    @Test("同一revisionでもfilePathが変われば新ファイル基準で再描画される")
    @MainActor
    func needsRenderDetectsFilePathChangeEvenWithSameRevision() async {
        let renderer = ViewerRenderer()
        renderer.surface = ViewerRendererMessageStubs.Surface()
        renderer.readiness.markReady()

        let fileA = URL(fileURLWithPath: "/tmp/task68-same-a.md")
        let fileB = URL(fileURLWithPath: "/tmp/task68-same-b.md")

        // fileA を revision 3 で描画済みの状態を模す。
        renderer.recordRendered(RenderedStateMirror(
            contentRevision: 3,
            fileType: .markdown,
            filePath: fileA,
            showLineNumbers: false,
            isSourceMode: false,
            truncation: Self.truncation
        ))

        // 内容バイト列が同一で dataHash が一致する fileB へ切替える
        // (revision が fileA と同じ 3 のまま据え置かれるケースを模す)。
        renderer.updateContent(
            "# same content", contentRevision: 3, fileType: .markdown,
            document: RenderDocument(url: fileB, documentID: nil),
            hasDeclaredHTMLCharset: nil, isSourceMode: false, showLineNumbers: false, truncation: Self.truncation
        )
        // applyRender の画像埋め込み(withBlockingWork)は別 Task で完了するため、ミラー反映を待つ。
        await waitUntilYielding { renderer.rendered.filePath == fileB }

        #expect(renderer.rendered.filePath == fileB)
    }

    // MARK: - pendingAppend 消費判定(追記で更新できない差があれば全文 render に倒す)

    // 追記経路はチャンクと切り詰め状態しか送らないため、それ以外の状態が同一サイクルで
    // 変わったのに追記へ吸収されると、その変化が 1 周期失われる。行番号トグルで一度
    // (TASK-68)、差分トグルでもう一度(TASK-320)起きた形の回帰テスト。

    /// 直近描画の状態。各ケースはここから 1 点だけ動かした「更新後」を作る。
    private static func renderedMirror() -> RenderedStateMirror {
        RenderedStateMirror(
            contentRevision: 5, fileType: .markdown, filePath: URL(fileURLWithPath: "/tmp/a.md"),
            showLineNumbers: true, isSourceMode: false,
            truncation: ViewerRenderer.TruncationState(isTruncated: true, lineCount: 100, failed: false),
            diffState: ViewerRenderer.DiffState.none
        )
    }

    struct AppendCase: Sendable, CustomTestStringConvertible {
        let label: String
        let pendingRevision: Int
        /// 直近描画から動かす 1 点。
        let mutate: @Sendable (inout RenderedStateMirror) -> Void
        let expected: Bool
        var testDescription: String {
            label
        }
    }

    private static let appendCases: [AppendCase] = [
        AppendCase(label: "追記だけの差(世代と切り詰め)なら増分追記できる", pendingRevision: 6, mutate: {
            $0.contentRevision = 6
            $0.truncation = ViewerRenderer.TruncationState(isTruncated: true, lineCount: 200, failed: false)
        }, expected: true),
        AppendCase(label: "pending の世代が更新後と食い違えば全文 render", pendingRevision: 4, mutate: {
            $0.contentRevision = 6
        }, expected: false),
        AppendCase(label: "行番号トグルが同じサイクルに合体したら全文 render", pendingRevision: 6, mutate: {
            $0.contentRevision = 6
            $0.showLineNumbers = false
        }, expected: false),
        // 追記経路は差分を送らないため、差分の変化を吸収させてはいけない。
        AppendCase(label: "差分トグルが同じサイクルに合体したら全文 render", pendingRevision: 6, mutate: {
            $0.contentRevision = 6
            $0.diffState = ViewerRenderer.DiffState(text: "@@ -1 +1 @@", layout: .inline)
        }, expected: false),
        AppendCase(label: "差分レイアウトの変更も全文 render", pendingRevision: 6, mutate: {
            $0.contentRevision = 6
            $0.diffState = ViewerRenderer.DiffState(text: nil, layout: .sideBySide)
        }, expected: false),
        AppendCase(label: "ファイル切替を伴うなら全文 render", pendingRevision: 6, mutate: {
            $0.contentRevision = 6
            $0.filePath = URL(fileURLWithPath: "/tmp/b.md")
        }, expected: false),
        AppendCase(label: "ソース表示への切替を伴うなら全文 render", pendingRevision: 6, mutate: {
            $0.contentRevision = 6
            $0.isSourceMode = true
        }, expected: false),
    ]

    @Test("追記で更新できる差だけのときに増分追記できる", arguments: appendCases)
    func canConsumePendingAppend(testCase: AppendCase) {
        let rendered = Self.renderedMirror()
        var incoming = rendered
        testCase.mutate(&incoming)
        let pending = PendingAppend(chunk: "next", revision: testCase.pendingRevision)

        let canConsume = RenderedStateMirror.canConsume(
            pending, incoming: incoming, rendered: rendered
        )

        #expect(canConsume == testCase.expected)
    }

    // MARK: - 同じ文書かの判定(isFileOrModeSwitch)

    /// リネームは同じ文書 ID のまま新しいパスで描き直される。パスで比べていた頃は、
    /// 描画済みミラーのパスを付け替えないとファイル切替として扱われ、保存済みスクロール位置が
    /// 注入されて現在位置が巻き戻った(TASK-401)。ID で比べれば付け替えが要らない(TASK-947.3)。
    /// 判定の 1 ケース。描画済みと今回の文書 ID、パスが違うか、期待する判定。
    struct SwitchCase: Sendable {
        let rendered: Int?
        let incoming: Int?
        let pathDiffers: Bool
        let expected: Bool
    }

    @Test("isFileOrModeSwitch は文書 ID で比べ、ID が無ければパスで比べる", arguments: [
        // リネーム: 同じ ID・違うパス
        SwitchCase(rendered: 1, incoming: 1, pathDiffers: true, expected: false),
        // 同じパスに別の文書(ID が違う)
        SwitchCase(rendered: 1, incoming: 2, pathDiffers: false, expected: true),
        // ID の無い描画済み: パスで比べる(同じパス)
        SwitchCase(rendered: nil, incoming: 1, pathDiffers: false, expected: false),
        // ID を持たないホスト: パスで比べる(違うパス)
        SwitchCase(rendered: nil, incoming: nil, pathDiffers: true, expected: true),
    ])
    func switchIsJudgedByDocumentID(_ testCase: SwitchCase) {
        let before = URL(fileURLWithPath: "/tmp/before.md")
        let after = testCase.pathDiffers ? URL(fileURLWithPath: "/tmp/after.md") : before
        let isSwitch = RenderedStateMirror.isFileOrModeSwitch(
            incoming: RenderedStateMirror(filePath: after, documentID: testCase.incoming, isSourceMode: false),
            rendered: RenderedStateMirror(filePath: before, documentID: testCase.rendered, isSourceMode: false)
        )
        #expect(isSwitch == testCase.expected)
    }
}
