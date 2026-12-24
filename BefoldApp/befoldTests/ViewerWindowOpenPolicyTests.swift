import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

/// 窓を開くときの純粋な判定(`ViewerWindowOpenPolicy.reusableController`)。
/// 候補のコントローラは実ウィンドウ付きで要るので MockedViewerWindowManager から取る
/// (判定そのものは候補を引数で受ける純関数なので、manager の状態には依らない)。
@Suite
@MainActor
struct ViewerWindowOpenPolicyTests {
    private let file = URL(fileURLWithPath: "/mock/only.md")

    /// スライド窓は再オープンの受け皿にならない(TASK-613)。`.currentTab` で候補がスライド窓だけなら
    /// nil を返し、呼び出し側は通常窓を新しく開く。
    @Test("currentTab: 候補がスライド窓だけなら再利用せず nil")
    func currentTabDoesNotReuseSlideWindow() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ViewerWindowOpenPolicyTests")
        defer { fixture.closeAll() }
        let slide = try #require(fixture.manager.openViewer(for: file, disposition: .slide))

        let reused = ViewerWindowOpenPolicy.reusableController(
            from: [slide], disposition: .currentTab, relativeTo: nil
        )

        #expect(reused == nil)
    }

    @Test("currentTab: スライド窓と通常窓が並んでいれば通常窓を返す")
    func currentTabPrefersViewerWindowOverSlide() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ViewerWindowOpenPolicyTests")
        defer { fixture.closeAll() }
        let slide = try #require(fixture.manager.openViewer(for: file, disposition: .slide))
        let viewer = try #require(fixture.manager.openViewer(for: file, disposition: .newWindow))

        let reused = ViewerWindowOpenPolicy.reusableController(
            from: [slide, viewer], disposition: .currentTab, relativeTo: nil
        )

        #expect(reused === viewer)
    }

    /// `.newTab` の重複抑止でも種別で絞る。スライド窓はタブへ合流しないので起点のグループに
    /// 居ることは無いが、判定は「候補を種別で絞ってから」の 1 箇所に置く。
    @Test("newTab: 起点のグループにスライド窓があっても候補にしない")
    func newTabDoesNotReuseSlideWindow() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ViewerWindowOpenPolicyTests")
        defer { fixture.closeAll() }
        let slide = try #require(fixture.manager.openViewer(for: file, disposition: .slide))

        let reused = ViewerWindowOpenPolicy.reusableController(
            from: [slide], disposition: .newTab, relativeTo: slide.window
        )

        #expect(reused == nil)
    }

    /// ⌘N の窓の印は文書が入っても残るので、範囲を狭めるのは文書が無い間だけに限る(TASK-963)。
    @Test("既存の窓を探す範囲を同じグループに絞るのは、文書が入る前の ⌘N の窓だけ")
    func existingWindowScopeNarrowsOnlyForEmptyNewWindow() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ViewerWindowOpenPolicyScope")
        defer { fixture.closeAll() }
        let controller = fixture.manager.documentless.openWindow(relativeTo: nil)
        let window = try #require(controller.window)

        let empty = ViewerWindowOpenPolicy.existingWindowScope(from: window)
        #expect(empty.disposition == .newTab)
        #expect(empty.sourceWindow === window)

        controller.switchFile(to: file)
        let filled = ViewerWindowOpenPolicy.existingWindowScope(from: window)
        #expect(filled.disposition == .currentTab)
        #expect(filled.sourceWindow == nil)
    }

    private func resolve(
        kind: ViewerWindowKind = .viewer, showSidebar: Bool? = nil, force: Bool = false, source: Bool? = nil
    ) -> Bool {
        ViewerWindowOpenPolicy.initialSidebarCollapsed(
            kind: kind, showSidebar: showSidebar, forceSidebarVisible: force,
            sourceCollapsed: source, remembered: false
        )
    }

    @Test("開閉の解決順は 種別 > CLI > フォルダー強制 > 起点の窓 > 最後の操作")
    func initialSidebarCollapsedResolutionOrder() {
        #expect(resolve(kind: .slide, showSidebar: true, force: true, source: false))
        #expect(resolve(showSidebar: false, force: true, source: false))
        #expect(!resolve(force: true, source: true))
        #expect(resolve(source: true))
        #expect(!resolve())
    }

    @Test("文書の無い窓を起点にした現在のタブへの要求だけを、その窓で受ける")
    func documentlessWindowHostsOnlyCurrentTabRequest() throws {
        let fixture = MockedViewerWindowManager(files: [], prefix: "ViewerWindowOpenPolicyBlank")
        defer { fixture.closeAll() }
        let blank = fixture.manager.documentless.open(relativeTo: nil)
        defer { blank.close() }
        let window = try #require(blank.window)

        #expect(ViewerWindowOpenPolicy.documentlessHost(.currentTab, relativeTo: window) === blank)
        #expect(ViewerWindowOpenPolicy.documentlessHost(.newTab, relativeTo: window) == nil)
        #expect(ViewerWindowOpenPolicy.documentlessHost(.newWindow, relativeTo: window) == nil)
        #expect(ViewerWindowOpenPolicy.tabBatchDisposition(relativeTo: window) == .currentTab)
    }

    /// 起点を名指しした現在のタブへの要求は、文書の無い窓を起点にした要求だけが送る。起点に既に文書が
    /// あれば、先の要求が入れた文書を上書きせず新しいタブにする(TASK-944.2)。
    @Test("文書のある窓を起点にした現在のタブへの要求は新しいタブにし、タブの一括オープンは新しいタブで始める")
    func documentSourceTurnsCurrentTabIntoNewTab() throws {
        let fixture = MockedViewerWindowManager(files: [file], prefix: "ViewerWindowOpenPolicyDocument")
        defer { fixture.closeAll() }
        let window = try #require(fixture.manager.openViewer(for: file)?.window)

        #expect(ViewerWindowOpenPolicy.documentlessHost(.currentTab, relativeTo: window) == nil)
        #expect(ViewerWindowOpenPolicy.effectiveDisposition(.currentTab, relativeTo: window) == .newTab)
        #expect(ViewerWindowOpenPolicy.effectiveDisposition(.currentTab, relativeTo: nil) == .currentTab)
        #expect(ViewerWindowOpenPolicy.tabBatchDisposition(relativeTo: window) == .newTab)
    }

    @Test("起点の行き先: 閉じていれば起点なし、開いていればそのまま")
    func resolveOriginCoversVanishedSource() {
        let source = ViewerDocumentWindow()
        source.isReleasedWhenClosed = false

        let live = ViewerWindowOpenPolicy.resolveOrigin(.currentTab, relativeTo: source, isOpen: { _ in true })
        #expect(live.sourceWindow === source && live.disposition == .currentTab)

        let closed = ViewerWindowOpenPolicy.resolveOrigin(.newTab, relativeTo: source, isOpen: { _ in false })
        #expect(closed.sourceWindow == nil && closed.disposition == .currentTab)
    }

    /// 起点に依存しない要求の種類は、起点が閉じても変えない。befold の窓でなければ判定しない。
    @Test("起点が閉じても新しい窓とスライドの要求はそのまま")
    func resolveOriginKeepsIntentOfRequest() {
        let source = ViewerDocumentWindow()
        source.isReleasedWhenClosed = false
        let closed = { (_: NSWindow) in false }

        for kind in [OpenDisposition.newWindow, .slide] {
            let origin = ViewerWindowOpenPolicy.resolveOrigin(kind, relativeTo: source, isOpen: closed)
            #expect(origin.disposition == kind && origin.sourceWindow == nil)
        }

        let foreign = NSWindow()
        foreign.isReleasedWhenClosed = false
        let passed = ViewerWindowOpenPolicy.resolveOrigin(.newTab, relativeTo: foreign, isOpen: closed)
        #expect(passed.sourceWindow === foreign && passed.disposition == .newTab)
    }
}
