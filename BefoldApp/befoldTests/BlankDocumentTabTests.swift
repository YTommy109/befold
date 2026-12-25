import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

@Suite
@MainActor
struct BlankDocumentTabTests {
    @Test("空タブも文書と同じツールバー構成を持ち、文書操作を無効にする")
    func blankKeepsDocumentToolbar() throws {
        let fixture = MockedViewerWindowManager(files: [])
        defer { fixture.closeAll() }
        let window = try #require(fixture.manager.documentless.open(relativeTo: nil).window)
        let toolbar = try #require(window.toolbar)
        #expect(window.toolbarStyle == .unified)
        #expect(toolbar.items.map(\.itemIdentifier) == ViewerToolbarController.layout.map(\.identifier))
        for entry in ViewerToolbarController.layout where entry.spec != nil {
            let item = try #require(toolbar.items.first { $0.itemIdentifier == entry.identifier })
            #expect(!Self.isOperable(item), "\(entry.identifier.rawValue) が押せる")
        }
    }

    /// 押せるかどうか。モード切替のように区画ごとに無効にする部品は、どれか 1 区画が押せれば押せる。
    private static func isOperable(_ item: NSToolbarItem) -> Bool {
        guard let control = item.view as? NSControl else { return item.isEnabled }
        guard control.isEnabled else { return false }
        guard let segmented = control as? NSSegmentedControl else { return true }
        return (0 ..< segmented.segmentCount).contains { segmented.isEnabled(forSegment: $0) }
    }

    @Test("File メニューの新しいタブは ⌘T を持つ")
    func newTabHasCommandT() throws {
        let file = try #require(MainMenuFixture().submenu(titledKey: "menu.file.title"))
        let item = try #require(file.items.first { $0.keyEquivalent == "t" })
        #expect(item.keyEquivalentModifierMask == .command)
        #expect(item.action == #selector(NSResponder.newWindowForTab(_:)))
    }

    @Test("File メニューの新しいウィンドウは ⌘N を持つ")
    func newWindowHasCommandN() throws {
        let file = try #require(MainMenuFixture().submenu(titledKey: "menu.file.title"))
        let item = try #require(file.items.first { $0.keyEquivalent == "n" })
        #expect(item.keyEquivalentModifierMask == .command)
        #expect(item.action == #selector(AppDelegate.newWindow(_:)))
    }

    @Test("空タブは選択され、文書や履歴を生成しない")
    func blankTabJoinsWithoutLoadingDocument() throws {
        let file = URL(fileURLWithPath: "/mock/first.md")
        let fixture = MockedViewerWindowManager(files: [file])
        defer { fixture.closeAll() }
        let first = try #require(fixture.manager.openViewer(for: file)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: first)
        defer { blank.close() }
        let window = try #require(blank.window)

        #expect(window.tabGroup === first.tabGroup)
        #expect(window.tabGroup?.selectedWindow === window)
        #expect(window.representedURL == nil)
        #expect(fixture.manager.documentPaths.count == 1)
        #expect(ViewerTabGrouping.viewerPath(of: window) == nil)
    }

    @Test("空タブでも View メニューのサイドバー 3 項目を選べる(GitHub #814)")
    func blankTabEnablesSidebarMenuItems() throws {
        let file = URL(fileURLWithPath: "/mock/first.md")
        let fixture = MockedViewerWindowManager(files: [file])
        defer { fixture.closeAll() }
        let first = try #require(fixture.manager.openViewer(for: file)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: first)
        defer { blank.close() }

        let state = SidebarDisplayMenuState.of(ActiveViewerProvider.viewer(of: blank.window))

        for change in [SidebarDisplayChange.toggleHiddenFiles, .toggleLayoutMode] {
            #expect(state.isEnabled(for: change))
        }
    }

    @Test("文書を選ぶと空タブの中で開く")
    func openingDocumentFillsBlankInPlace() throws {
        let files = ["first", "chosen", "last"].map { URL(fileURLWithPath: "/mock/\($0).md") }
        let fixture = MockedViewerWindowManager(files: files)
        defer { fixture.closeAll() }
        let first = try #require(fixture.manager.openViewer(for: files[0])?.window)
        let blank = fixture.manager.documentless.open(relativeTo: first)
        defer { blank.close() }
        let blankWindow = try #require(blank.window)
        let last = try #require(fixture.manager.openViewer(
            for: files[2], disposition: .newTab, relativeTo: blankWindow
        )?.window)
        let chosen = try #require(fixture.manager.openViewer(
            for: files[1], disposition: .currentTab, relativeTo: blankWindow
        )?.window)

        #expect(chosen === blankWindow)
        #expect(first.tabGroup?.windows == [first, chosen, last])
        #expect(first.tabGroup?.selectedWindow === chosen)
        #expect(fixture.manager.documentlessControllers.isEmpty)
    }

    /// 文書の窓のサイドバーで同じファイルを選んだときと同じく、その場で開く(TASK-944 の決定)。
    @Test("同じタブグループで開いているファイルを選んでも、空タブの中で開く")
    func openingExistingFileOpensInBlank() throws {
        let file = URL(fileURLWithPath: "/mock/first.md")
        let fixture = MockedViewerWindowManager(files: [file])
        defer { fixture.closeAll() }
        let first = try #require(fixture.manager.openViewer(for: file)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: first)
        defer { blank.close() }
        let blankWindow = try #require(blank.window)

        let opened = fixture.manager.openViewer(for: file, disposition: .currentTab, relativeTo: blankWindow)

        #expect(opened === blank)
        #expect(first.tabGroup?.windows == [first, blankWindow])
        #expect(fixture.manager.controllers(showing: file).count == 2)
    }

    /// 開くパネルと Quick Open はこの 1 つの値から起点を決める(TASK-944.3)。
    @Test("窓の起点のフォルダーは、文書があればその親、無ければサイドバーの表示中フォルダー", testTimeLimit())
    func originDirectoryFollowsDocumentOrSidebar() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "a.md", contents: "fixture")
        let inner = try tmp.file(atPath: "elsewhere/b.md", contents: "fixture")
        let elsewhere = inner.deletingLastPathComponent()
        let fixture = MockedViewerWindowManager(files: [file, inner], directories: [elsewhere])
        defer { fixture.closeAll() }
        let document = try #require(fixture.manager.openViewer(for: file))
        // サイドバーを文書の外へ動かしても、起点は文書の親のまま。
        document.fileListDidRequestNavigation(to: elsewhere)
        await document.sidebar.awaitSettled()
        #expect(document.fileListModel.currentDirectory.normalizedPathKey == elsewhere.normalizedPathKey)
        let blank = fixture.manager.documentless.open(relativeTo: nil)
        defer { blank.close() }

        let origin = { ViewerWindowOpenPolicy.originDirectory(of: $0)?.normalizedPathKey }
        #expect(origin(document) == file.deletingLastPathComponent().normalizedPathKey)
        #expect(origin(blank) == fixture.manager.shared.home.normalizedPathKey)
        #expect(ViewerWindowOpenPolicy.originDirectory(of: nil) == nil)
    }

    @Test("単独の空タブは閉じると管理台帳から消える")
    func standaloneBlankIsReleasedOnClose() {
        let fixture = MockedViewerWindowManager(files: [])
        let blank = fixture.manager.documentless.open(relativeTo: nil)
        #expect(fixture.manager.documentlessControllers.count == 1)
        blank.close()
        #expect(fixture.manager.documentlessControllers.isEmpty)
    }
}
