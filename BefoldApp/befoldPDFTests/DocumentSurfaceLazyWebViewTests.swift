import AppKit
@testable import befold
import BefoldKit
import BefoldRenderKit
import BefoldTestSupport
import SwiftUI
import Testing
import WebKit

/// **PDF だけを開いた窓では WKWebView を作らない**（TASK-564.7）。
///
/// 破れても画面は正しいまま（速いか遅いかの差にしかならない）ので、
/// 判定を純関数で固定し、階層へ現れないことを PDF の 1 件で数える。
@MainActor
@Suite
struct DocumentSurfaceLazyWebViewTests {
    private static var retained: [NSView] = []

    private func makeStack(store: ViewerStore, opening: FileType) -> DocumentSurfaceStack {
        let storage = InMemoryKeyValueStorage()
        return DocumentSurfaceStack(
            store: store,
            isRequestLanded: { true },
            openingFileType: opening,
            isVisible: true,
            findOptionsPreference: FindOptionsPreference(storage: storage),
            headingJump: WindowDefault(storage: storage, key: SettingKeys.headingJumpLevels).binding(),
            codeFontFamily: nil,
            codeFontSizePoints: nil,
            csvGrouping: true,
            csvNegativeStyle: .plain,
            rendererDelegate: WeakRendererDelegate(nil),
            webViewProxy: WebViewProxy(),
            pdfFind: PDFFindModel(pdfViewProxy: PDFViewProxy(), caseSensitive: { false }),
            pdfViewProxy: PDFViewProxy(),
            pdfPageIndicator: PDFPageIndicatorModel(pdfViewProxy: PDFViewProxy()),
            pdfActions: PDFSurfaceActions(onZoomChanged: { _ in }, onRotate: { _ in }),
            diffDisplayPreference: DiffDisplayPreference(storage: storage),
            shortcutHint: ShortcutHintModel(
                preference: ShortcutHintPreference(storage: storage), isAllowed: true, mainMenu: { nil }
            )
        )
    }

    private func host(_ stack: DocumentSurfaceStack) -> NSView {
        let view = NSHostingView(rootView: stack)
        view.frame = NSRect(x: 0, y: 0, width: 400, height: 400)
        view.layoutSubtreeIfNeeded()
        Self.retained.append(view)
        return view
    }

    private func webViews(in view: NSView) -> [WKWebView] {
        [view as? WKWebView].compactMap(\.self) + view.subviews.flatMap { webViews(in: $0) }
    }

    private func landHTML(hasExecutableScript: Bool, revision: Int, in store: ViewerStore) {
        _ = store.contentState.applyDisplayState(ViewerContentState.DisplayState(
            fileType: .html, contentHash: revision, chunkSession: nil, rejectReason: nil,
            isTruncated: false, content: "<p>\(revision)</p>", data: nil, tracksLineCount: false,
            htmlTraits: HTMLTraits(hasDeclaredCharset: true, hasExecutableScript: hasExecutableScript)
        ))
    }

    private func makeStore() -> ViewerStore {
        ViewerStore(
            lineNumbers: WindowDefault(storage: InMemoryKeyValueStorage(), key: SettingKeys.showLineNumbers).binding(),
            contentState: ViewerContentState()
        )
    }

    /// 配線の確認は 1 件だけ実階層で見る。判定そのものは下の純関数テストが持つ
    /// （実 WKWebView を生成して固定時間待っていた旧テストの置き換え。TASK-662.2）。
    @Test("PDF を開く窓では WKWebView が作られない")
    func doesNotBuildTheWebSurfaceForPDF() {
        let store = makeStore()

        let view = host(makeStack(store: store, opening: .pdf))

        #expect(webViews(in: view).isEmpty)
    }

    /// スクリプトの案内(TASK-957)は面の下に並ぶ。出入りで面の位置が変わると、SwiftUI が
    /// WKWebView を作り直し、白フラッシュと倍率の初期化が起きる(TASK-266)。
    @Test("スクリプトの案内が出入りしても WKWebView は作り直されず、案内のぶんだけ縮む")
    func keepsTheWebSurfaceWhenTheScriptsNoticeToggles() async throws {
        let store = makeStore()
        landHTML(hasExecutableScript: false, revision: 1, in: store)
        let view = host(makeStack(store: store, opening: .html))
        let webView = try #require(webViews(in: view).first)
        let fullHeight = webView.frame.height

        landHTML(hasExecutableScript: true, revision: 2, in: store)
        await waitUntilOnMainActor { view.layoutSubtreeIfNeeded(); return webView.frame.height < fullHeight }
        #expect(webViews(in: view) == [webView])

        landHTML(hasExecutableScript: false, revision: 3, in: store)
        await waitUntilOnMainActor { view.layoutSubtreeIfNeeded(); return webView.frame.height == fullHeight }
        #expect(webViews(in: view) == [webView])
    }

    @Test(
        "面が要るかは、作成済みか・着地した種別（未着地なら開く対象）が PDF 以外かで決まる",
        arguments: [
            // 未着地: 開く対象の種別で判断する。
            (false, FileType?.none, FileType.pdf as FileType?, false),
            (false, nil, .markdown, true),
            // 文書の無い窓(TASK-944.1): 開く対象も着地した内容も無ければ作らない。
            (false, nil, nil, false),
            // 着地後は着地した種別が唯一の情報源（開く対象が古くても影響しない）。
            (false, .markdown, .pdf, true),
            (false, .pdf, .markdown, false),
            // 一度作った面は PDF へ戻しても壊さない（TASK-266）。
            (true, .pdf, .pdf, true),
            (true, nil, .pdf, true),
        ]
    )
    func needsWebSurface(hasWebSurface: Bool, landed: FileType?, opening: FileType?, expected: Bool) {
        #expect(
            DocumentSurfaceStack.needsWebSurface(
                hasWebSurface: hasWebSurface, landedFileType: landed, openingFileType: opening
            ) == expected
        )
    }
}
