import BefoldKit
import BefoldRenderKit
import SwiftUI

/// 表示中ファイルの**描画面**とその上に重なるオーバーレイを組み立てる層。
///
/// 描画サーフェスへの配線（どの値をどの面へ渡すか）と、非対応・読み込み中の
/// オーバーレイをここに閉じる。`ViewerContentView` はフォルダー一覧との
/// 出し分けだけを持ち、レンダラの入力を 1 つも知らない。
///
/// 分けた理由は行数ではない（切り出す前の `ViewerContentView` は 111 行だった）。
/// **描画面が 2 枚になる**（TASK-564.1 で PDF を `PDFView` で描く）と、
/// フォルダー一覧との出し分けと同じ場所に 2 枚目のサーフェス配線が並び、
/// 「どちらを見せるか」の判定が 2 種類（フォルダー vs ファイル / WebView vs PDF）
/// 同居する。判定の粒度が違うものを 1 つの View に置かないための分割（TASK-564.6）。
///
/// **サーフェスは破棄・再生成しない。** 非対応時も読み込み中も面は生かしたまま
/// 上に重ねる。差し替えにすると行を通過するたびに描画面が作り直され、
/// 白フラッシュと stale な初期倍率が出る（TASK-266）。
struct DocumentSurfaceStack: View {
    /// 倍率・スクロール復元位置を含む、この窓のライブな表示状態。
    /// ファイル単位の保存ストア（`ZoomStore`）や窓の記憶（`WindowPresentationMemory`）は
    /// **ここへ渡さない**。渡すと body の再評価のたびに読み直すことになり、他窓が書いた値を
    /// 生きている窓が拾ってしまう（ADR 0002「文書の状態の規則」1）。
    let store: ViewerStore
    /// 本文が要求中の文書に着地したか(`DocumentSource.isRequestLanded`)。差分を未確定にする判定に使う。
    /// 読み込みの型そのものはビューへ渡さない(開く・読み直す口をビュー層へ見せない)。
    let isRequestLanded: () -> Bool
    /// この窓が開く対象の種別。**内容が着地するまでのあいだだけ**、どの面を
    /// 用意するかの判断に使う(`needsWebSurface`)。着地後は `contentState.fileType` が
    /// 唯一の情報源になるので、この値が古くなっても影響しない。
    let openingFileType: FileType?
    /// この文書が画面に出ているか。フォルダー一覧を重ねている間は false になる。
    /// 見えていない文書の再描画を止めるために各サーフェスへ配る（ADR 0002 段 5）。
    let isVisible: Bool
    let findOptionsPreference: FindOptionsPreference
    /// 見出しジャンプの設定（出発点と書き戻し口）。
    let headingJump: WindowDefaultBinding<HeadingJumpLevels>
    /// ロード時に JS へ注入するソースビュー等幅フォントファミリー名。nil はシステム既定。
    let codeFontFamily: String?
    /// ロード時に JS へ注入するソースビューのコードフォントサイズ(pt)。nil は未カスタマイズ。
    let codeFontSizePoints: Double?
    let csvGrouping: Bool
    let csvNegativeStyle: CsvNegativeStyle
    /// JS 側の出来事の通知先（倍率・スクロール位置・リンク・パス解決・続きを読み込む）。
    let rendererDelegate: WeakRendererDelegate
    let webViewProxy: WebViewProxy
    /// PDF の面への橋渡し。面ごとに 1 つで、束(`DocumentSurfaces`)が持つものを受け取る。
    /// PDF 面の検索の状態。束(`DocumentSurfaces`)が持つものを受け取る。
    let pdfFind: PDFFindModel
    let pdfViewProxy: PDFViewProxy
    /// ページ位置の表示（TASK-578.1）。窓ごとに 1 個で、面へは読みに行くだけ。
    let pdfPageIndicator: PDFPageIndicatorModel
    /// PDF の面と窓のあいだの受け渡し(倍率の通知・回転の要求)。
    let pdfActions: PDFSurfaceActions
    /// 差分のレイアウト設定。全ウィンドウ共有（差分を出すかどうかは store の表示モードが持つ）。
    let diffDisplayPreference: DiffDisplayPreference
    /// PDF の検索バーのボタンを押したときのショートカット表示。
    let shortcutHint: ShortcutHintModel

    /// レンダラへ渡す差分の状態。差分表示モードでなければ本文があっても差分を出さない
    /// (取得側が止まっていても、表示側でも同じ答えになるようにする)。
    private var diffState: ViewerRenderer.DiffState {
        Self.rendererDiffState(store: store, isContentLanded: isRequestLanded(), layout: diffDisplayPreference.layout)
    }

    /// store の状態からレンダラへ渡す差分の状態を導く。ビューとテストが同じ入力の取り方を
    /// 共有するための口(着地の判定を呼び出し側ごとに書かせない)。
    static func rendererDiffState(
        store: ViewerStore, isContentLanded: Bool, layout: ViewerDiffLayout
    ) -> ViewerRenderer.DiffState {
        rendererDiffState(
            mode: store.displayMode, content: store.diffContent, layout: layout,
            isContentLanded: isContentLanded
        )
    }

    /// `diffState` の導出そのもの。viewer は「レンダリング表示 + 差分あり」をレンダリング差分
    /// として描く(TASK-483)ため、差分を渡すのは差分モード(`.diff` / `.renderedDiff`)の
    /// ときだけでなければならない。`.rendered` に差分が漏れると通常のプレビューが差分表示に
    /// 化ける。この約束をテストで押さえるため、ビューから切り離した純関数にしてある。
    ///
    /// `isContentLanded` は、本文(`contentState.filePath`)が現在のファイルに着地しているか。
    /// 着地前の差分モードは中身を問わず未確定にする(TASK-942)。差分の取得はファイル切替の
    /// 時点で始まるため、切替先の差分が本文より先に着地しうる。また切替直後の「差分なし」は
    /// 旧ファイルの本文と組になる。どちらを渡しても、旧ファイルの本文が差分なし・別ファイルの
    /// 差分つきで描かれる。既定値を持たせないのは、呼び出し側が判定を渡し忘れないようにするため。
    static func rendererDiffState(
        mode: ViewerDisplayMode, content: ViewerDiffContent, layout: ViewerDiffLayout,
        isContentLanded: Bool
    ) -> ViewerRenderer.DiffState {
        guard mode.showsDiff else { return .none }
        guard isContentLanded else { return .pending }
        // レンダリング差分はレイアウトを使わない(常に 1 カラム)。設定値をそのまま載せると、
        // 全窓共有の設定を別の窓で ⌘\\ したときに DiffState が変わり、この窓まで全体を
        // 描き直す(Markdown の再 parse と mermaid の再描画)。
        let effectiveLayout: ViewerDiffLayout = mode == .renderedDiff ? .inline : layout
        switch content {
        case .unavailable: return .none
        case .pending: return .pending
        case let .diff(text): return ViewerRenderer.DiffState(text: text, layout: effectiveLayout)
        }
    }

    /// いま PDF を描いているか。**この判定はどの面を見せるかにしか使わない。**
    /// 命令の宛先(ズーム・印刷・スクロール位置)は `DocumentSurfaces.operating(on:)` が
    /// 同じ `contentState.fileType` から決める(ADR 0009)。
    private var showsPDF: Bool {
        store.contentState.fileType == .pdf
    }

    /// WKWebView の面を階層へ入れるか。**PDF だけを開いた窓では作らない**(TASK-564.7)。
    ///
    /// PDF は `PDFView` が描くので viewer.html は要らないが、面を素直に並べると
    /// WKWebView の生成と viewer バンドル(816KB)の読み込みが窓ごとに走る。実測では
    /// 窓を開いてから PDF が出るまで約 320ms のうち、生成だけで 51ms、その後の
    /// メインスレッドの詰まりが 172ms あった。
    ///
    /// **これは生成の遅延であって破棄ではない。** 一度作った面は以後ずっと残す
    /// (TASK-266 の「行を通過するたびに作り直さない」はそのまま守る)。既に作ってあるか
    /// どうかは proxy が持つ参照がそのまま表すので、別の記憶を新設しない。
    private var needsWebSurface: Bool {
        Self.needsWebSurface(
            hasWebSurface: webViewProxy.webView != nil,
            landedFileType: store.contentState.filePath == nil ? nil : store.contentState.fileType,
            openingFileType: openingFileType
        )
    }

    /// `needsWebSurface` の判定本体。実 WKWebView を階層へ出さずに測れるよう
    /// 入力を値で受ける(TASK-662.2)。`landedFileType` は内容が着地していなければ nil。
    ///
    /// 開こうとしている / 開いている文書が PDF かは、
    /// **内容が着地するまでは `openingFileType`(窓が開く対象の種別)で判断する。**
    /// 着地前の `contentState.fileType` は既定のままなので、それだけで判断すると
    /// 必ず WKWebView を作ってしまい目的を果たさない。`DocumentSource.requestedFileType` も
    /// 使えない——分割ビューの構築(= この View の最初の評価)は
    /// `openInitialDocument` より**先**に走るため、そこではまだ既定値のままになる
    /// (実測: PDF を開いても `makeNSView` が呼ばれた)。
    ///
    /// 宛先の決定(`DocumentSurfaces.operating(on:)`)が提示予定の種別を**使わない**のとは
    /// 逆の判断だが、性質が違う——あちらは fail-silent(命令が無言で捨てられる)、
    /// こちらは fail-safe(判断を外しても面が少し遅れて作られるだけ)。
    ///
    /// 文書を持たずに開いた窓は、開く対象も着地した内容も無いので作らない(TASK-944.1)。
    /// 最初の文書が着地した時点で、PDF の窓から別の種別へ移ったときと同じく遅れて作られる。
    static func needsWebSurface(
        hasWebSurface: Bool, landedFileType: FileType?, openingFileType: FileType?
    ) -> Bool {
        guard let fileType = landedFileType ?? openingFileType else { return hasWebSurface }
        return hasWebSurface || fileType != .pdf
    }

    var body: some View {
        // 面の束は常に先頭へ置く。案内の有無で位置が変わると面が作り直される(TASK-266)。
        VStack(spacing: 0) {
            surfaces
            if store.contentState.showsScriptsDisabledNotice(isSourceMode: store.isSourceMode) {
                HTMLScriptsDisabledNotice()
            }
        }
    }

    private var surfaces: some View {
        ZStack {
            if needsWebSurface {
                ViewerWebView(
                    content: store.contentState.content,
                    contentRevision: store.contentState.contentRevision,
                    fileType: store.contentState.fileType,
                    filePath: store.contentState.filePath,
                    documentID: store.contentState.documentID,
                    hasDeclaredHTMLCharset: store.contentState.htmlTraits?.hasDeclaredCharset,
                    isSourceMode: store.isSourceMode,
                    showLineNumbers: store.showLineNumbers,
                    diffState: diffState,
                    isTruncated: store.contentState.isTruncated,
                    lineCount: store.contentState.displayedLineCount,
                    loadFailed: store.contentState.loadFailed,
                    isVisible: isVisible,
                    initialZoom: store.zoom,
                    codeFontFamily: codeFontFamily,
                    codeFontSizePoints: codeFontSizePoints,
                    csvGrouping: csvGrouping,
                    csvNegativeStyle: csvNegativeStyle,
                    scrollPositionToRestore: store.scrollPositionToRestore,
                    revealLineRequest: store.revealLineRequest,
                    rendererDelegate: rendererDelegate,
                    findOptionsPreference: findOptionsPreference,
                    headingJump: headingJump,
                    webViewProxy: webViewProxy,
                    rendererFeatures: .allEnabled
                )
                .opacity(store.contentState.isRejected || showsPDF ? 0 : 1)
                .allowsHitTesting(!showsPDF)
            }

            // PDF の面。WebView と同じく差し替えず、重ね順で出し分ける。
            // 見せていない間は data に nil を渡し、面が古い文書を抱えたままにしない。
            PDFPreviewView(
                data: showsPDF ? store.contentState.data : nil,
                contentRevision: store.contentState.contentRevision,
                isVisible: isVisible,
                initialZoom: store.zoom,
                scrollPositionToRestore: store.scrollPositionToRestore,
                rotation: store.pdfRotation,
                pdfViewProxy: pdfViewProxy,
                pdfFind: pdfFind,
                onZoomChanged: pdfActions.onZoomChanged
            )
            .opacity(store.contentState.isRejected || !showsPDF ? 0 : 1)
            .allowsHitTesting(showsPDF)

            // 回転コントロールと検索バー。PDF の面と**同じ条件**で出す(条件は 1 箇所)。
            // 検索バーを開いている間は回転を出さない——どちらも右上に置くので、
            // 同時に出すと重なる。回転は検索を閉じれば戻る。
            if showsPDF, !store.contentState.isRejected {
                if pdfFind.isOpen {
                    PDFFindOverlay(
                        model: pdfFind,
                        caseSensitive: findOptionsPreference.caseSensitive,
                        onToggleCaseSensitive: {
                            findOptionsPreference.caseSensitive.toggle()
                            pdfFind.reapplyOptions()
                        },
                        shortcutHint: shortcutHint
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                } else {
                    PDFRotationOverlay(onRotate: pdfActions.onRotate)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                // ページ位置は**常時**出す。右上の 2 つと違って操作ではないので、
                // 検索中に引っ込める理由が無い。置き場が左下なのでどちらとも重ならない。
                PDFPageIndicator(model: pdfPageIndicator)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }

            if let reason = store.contentState.rejectReason {
                UnsupportedFileView(fileURL: store.contentState.filePath, rejectReason: reason)
            } else if store.contentState.showsLoadingIndicator {
                LoadingIndicatorView()
            }
        }
    }
}
