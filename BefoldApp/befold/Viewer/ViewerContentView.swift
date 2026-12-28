import BefoldKit
import BefoldRenderKit
import SwiftUI

/// プレビュー領域。**フォルダー一覧とファイルの描画面の出し分けだけ**を持つ。
///
/// 描画面そのものへの配線（レンダラへ渡す値・非対応時のオーバーレイ）は
/// `DocumentSurfaceStack` にある。判定の粒度が違うもの（フォルダー vs ファイル と、
/// どの描画面でファイルを描くか）を 1 つの View に同居させないための分割（TASK-564.6）。
struct ViewerContentView: View {
    /// 倍率・スクロール復元位置を含む、この窓のライブな表示状態。
    /// ファイル単位の保存ストア(`ZoomStore`)や窓の記憶(`WindowPresentationMemory`)は
    /// **ここへ渡さない**。渡すと body の再評価のたびに読み直すことになり、他窓が書いた値を
    /// 生きている窓が拾ってしまう(ADR 0002「文書の状態の規則」1)。
    /// 読む契機は ViewerWindowController 側の提示開始 3 箇所に限る。
    let store: ViewerStore
    /// 本文が要求中の文書に着地したか。`DocumentSurfaceStack.isRequestLanded` へそのまま渡す。
    let isRequestLanded: () -> Bool
    /// この窓が開く対象の種別。描画面を先に用意するかどうかの判断にだけ使う
    /// (`DocumentSurfaceStack.openingFileType`)。文書を持たずに開いた窓では nil。
    let openingFileType: FileType?
    let findOptionsPreference: FindOptionsPreference
    /// 見出しジャンプの設定(出発点と書き戻し口)。
    let headingJump: WindowDefaultBinding<HeadingJumpLevels>
    /// ロード時に JS へ注入するソースビュー等幅フォントファミリー名。nil はシステム既定。
    let codeFontFamily: String?
    /// ロード時に JS へ注入するソースビューのコードフォントサイズ(pt)。nil は未カスタマイズ
    /// (CSS 側の calc(本文*0.75) フォールバックへ委ね、アクセシビリティ文字サイズに追従する)。
    let codeFontSizePoints: Double?
    let csvGrouping: Bool
    let csvNegativeStyle: CsvNegativeStyle
    let fileListModel: FileListModel
    /// 本文に何を出すか(ADR 0013)。読むだけで、書くのは窓の入口。
    let presentationIntent: PresentationIntent
    /// JS 側の出来事の通知先(倍率・スクロール位置・リンク・パス解決・続きを読み込む)。
    let rendererDelegate: WeakRendererDelegate
    let onSelectFile: (URL) -> Void
    let onNavigateToFolder: (URL) -> Void
    let webViewProxy: WebViewProxy
    let pdfFind: PDFFindModel
    let pdfViewProxy: PDFViewProxy
    let pdfPageIndicator: PDFPageIndicatorModel
    /// PDF の面と窓のあいだの受け渡し。クロージャを 1 つずつ増やすと注入が
    /// 3 つを超えるため、PDF 面まわりの受け渡しは 1 つの値にまとめる
    /// (`docs/dev/rules/product-code.md` の責務分離節)。
    let pdfActions: PDFSurfaceActions
    /// 差分のレイアウト設定。全ウィンドウ共有(差分を出すかどうかは store の表示モードが持つ)。
    let diffDisplayPreference: DiffDisplayPreference
    /// 押したボタンのショートカット表示。
    let shortcutHint: ShortcutHintModel

    /// プレビューエリアが表示すべき対象。サイドバーの選択からは導かない(ADR 0013)。
    private var previewTarget: PreviewTarget {
        presentationIntent.target
    }

    var body: some View {
        // フォルダー表示でも描画面を階層に残す。差し替えにすると行を通過する
        // たびに WKWebView が破棄・再生成され、フォーカス移動が待たされる(TASK-266)。
        let folderURL = previewTarget.folderURL
        // 文書を出していないとき(フォルダー一覧・空タブの画面)は描画面を隠す。
        let showsDocument = previewTarget.presentsDocument
        ZStack {
            DocumentSurfaceStack(
                store: store,
                isRequestLanded: isRequestLanded,
                openingFileType: openingFileType,
                isVisible: showsDocument,
                findOptionsPreference: findOptionsPreference,
                headingJump: headingJump,
                codeFontFamily: codeFontFamily,
                codeFontSizePoints: codeFontSizePoints,
                csvGrouping: csvGrouping,
                csvNegativeStyle: csvNegativeStyle,
                rendererDelegate: rendererDelegate,
                webViewProxy: webViewProxy,
                pdfFind: pdfFind,
                pdfViewProxy: pdfViewProxy,
                pdfPageIndicator: pdfPageIndicator,
                pdfActions: pdfActions,
                diffDisplayPreference: diffDisplayPreference,
                shortcutHint: shortcutHint
            )
            .opacity(showsDocument ? 1 : 0)
            .accessibilityHidden(!showsDocument)
            .allowsHitTesting(showsDocument)

            if let folderURL {
                FolderListingView(
                    directory: folderURL,
                    sortOrder: fileListModel.display.sortOrder,
                    showHiddenFiles: fileListModel.display.showHiddenFiles,
                    filter: fileListModel.listFilter,
                    source: fileListModel.listingSource(for: folderURL),
                    openFile: store.contentState.filePath,
                    metadataRevision: store.contentState.contentRevision,
                    onSelectFile: onSelectFile,
                    onNavigateToFolder: onNavigateToFolder
                )
            } else if previewTarget == .empty {
                EmptyTabView()
            }

            // フォルダー一覧や空タブでもサイドバーと履歴のボタンは押せるので、描画面の中ではなくここに重ねる。
            ShortcutHintOverlay(model: shortcutHint)
        }
    }
}
