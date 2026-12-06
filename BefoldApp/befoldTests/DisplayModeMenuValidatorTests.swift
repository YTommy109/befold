import AppKit
@testable import befold
import Testing

/// View メニューの表示モード項目(⌘1 / ⌘2 の側・⌘3 の差分・⌘\\ のレイアウト)の validate(TASK-934)。
/// `ViewerMenuValidatorTests` から分けたのは型本体の行数上限のため。スタブは同じ形。
@MainActor
@Suite
struct DisplayModeMenuValidatorTests {
    /// 判定に要る値だけを持つスタブ。既定は「文書を提示していて何でもできる」状態。
    private final class StubSource: ViewerMenuValidationSource {
        var capabilities: ViewerCapabilities = .init(
            isPresentingDocument: true, isRejected: false, isRenderable: true,
            isBinaryContent: false, showsCodeContent: true, showsDiff: true,
            supportsSourceMode: true, supportsDiffDisplay: true, supportsRenderedDiff: false, supportsFind: true,
            gitDiffAvailability: .changed, isDirectHTMLMode: false, supportsHeadingJump: true,
            codeLanguage: "swift"
        )
        var isSourceMode = false
        var showLineNumbers = false
        var isBookmarked = false
        var canGoBack = false
        var canGoForward = false
        var effectiveDisplayMode: ViewerDisplayMode = .rendered
        var isDiffLayoutSideBySide = false
        var isSidebarCollapsed = false
        var allowsSidebar = true
        var comparisonMenuState = ComparisonMenuState(
            current: .parentBranch, selectable: [.parentBranch, .head], isAvailable: true
        )
    }

    private func makeItem(_ action: Selector, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: action, keyEquivalent: "")
        item.tag = tag
        return item
    }

    @Test("表示の側の項目は現在の側にだけチェックを付け、選べるものだけを有効にする")
    func checksCurrentDisplayMode() {
        let source = StubSource()
        source.effectiveDisplayMode = .source
        // 画像・PDF 相当(ソースを持たない)。プレビューだけが選べる。
        source.capabilities = ViewerCapabilities(
            isPresentingDocument: true, isRejected: false, isRenderable: true,
            isBinaryContent: true, showsCodeContent: false, supportsSourceMode: false,
            supportsDiffDisplay: false, supportsRenderedDiff: false, supportsFind: true,
            gitDiffAvailability: .changed, isDirectHTMLMode: false, supportsHeadingJump: true,
            codeLanguage: "swift"
        )

        let selector = #selector(ViewerWindowController.selectDisplayMode(_:))
        for side in ModeSegments.all {
            let item = makeItem(selector, tag: ModeSegments.menuItemTag(for: side))
            let enabled = ViewerMenuValidator.validate(item, source: source)

            #expect(enabled == source.capabilities.canSelect(side))
            #expect(item.state == (side == .source ? .on : .off))
        }
    }

    /// 差分表示中も、チェックはいまの側に付く(モード一致で判定すると ⌘1 / ⌘2 のどちらにも付かない)。
    @Test("差分表示中は差分を出している側の項目にチェックが付く", arguments: [
        (ViewerDisplayMode.diff, ViewerDisplayMode.source),
        (.renderedDiff, .rendered),
    ])
    func checksSideWhileShowingDiff(mode: ViewerDisplayMode, checkedSide: ViewerDisplayMode) {
        let source = StubSource()
        source.effectiveDisplayMode = mode
        for side in ModeSegments.all {
            let item = makeItem(
                #selector(ViewerWindowController.selectDisplayMode(_:)), tag: ModeSegments.menuItemTag(for: side)
            )
            _ = ViewerMenuValidator.validate(item, source: source)
            #expect(item.state == (side == checkedSide ? .on : .off))
        }
    }

    @Test("差分のオン・オフ項目は題名で状態を示し、差分表示中は git が使えなくても切れる")
    func diffToggleItemReflectsState() {
        let source = StubSource()
        // Markdown 相当で、git が使えない(差分はどちらの側でも選べない)。
        source.capabilities = ViewerCapabilities(
            isPresentingDocument: true, isRejected: false, isRenderable: true,
            isBinaryContent: false, showsCodeContent: false, supportsSourceMode: true,
            supportsDiffDisplay: true, supportsRenderedDiff: true, supportsFind: true,
            gitDiffAvailability: .unavailable, isDirectHTMLMode: false, supportsHeadingJump: true,
            codeLanguage: nil
        )
        let item = makeItem(#selector(ViewerWindowController.toggleDiff(_:)))

        source.effectiveDisplayMode = .rendered
        #expect(!ViewerMenuValidator.validate(item, source: source))
        #expect(item.title == ViewerCommandTitles.diff(isShown: false))

        source.effectiveDisplayMode = .renderedDiff
        #expect(ViewerMenuValidator.validate(item, source: source))
        #expect(item.title == ViewerCommandTitles.diff(isShown: true))
    }

    @Test("タグが表示モードに対応しない項目は無効にする")
    func rejectsUnknownDisplayModeTag() {
        let item = makeItem(#selector(ViewerWindowController.selectDisplayMode(_:)), tag: -1)

        #expect(!ViewerMenuValidator.validate(item, source: StubSource()))
    }

    @Test("差分レイアウト切替のチェックは現在のレイアウトを映す")
    func reflectsDiffLayout() {
        let source = StubSource()
        let item = makeItem(#selector(ViewerWindowController.toggleDiffLayout(_:)))

        #expect(ViewerMenuValidator.validate(item, source: source))
        #expect(item.state == .off)

        source.isDiffLayoutSideBySide = true
        #expect(ViewerMenuValidator.validate(item, source: source))
        #expect(item.state == .on)
    }
}
