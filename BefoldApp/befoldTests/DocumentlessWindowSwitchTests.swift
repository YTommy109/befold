import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

/// 空タブ(文書の無い窓)でファイルを選ぶと、窓の中で文書が開く(TASK-944.2)。窓が置き換わらないので、
/// サイドバーの位置・開閉・展開・比較基準は窓に残る(かつての置き換えで引き継いでいたもの: TASK-914 / 919)。
@Suite
@MainActor
struct DocumentlessWindowSwitchTests {
    private let first = URL(fileURLWithPath: "/mock/folder/first.md")
    private let second = URL(fileURLWithPath: "/mock/folder/second.md")

    private func makeSource(
        in fixture: MockedViewerWindowManager, collapsed: Bool
    ) throws -> (window: NSWindow, sidebar: RecordingSidebarCollapsible) {
        let controller = try #require(fixture.manager.openViewer(for: first))
        let sidebar = RecordingSidebarCollapsible()
        sidebar.resolvedSidebarCollapsed = collapsed
        controller.sidebarCollapsible = sidebar
        return try (#require(controller.window), sidebar)
    }

    @Test("サイドバーでファイルを選ぶと、空タブの中で文書が開く")
    func selectingFileOpensInBlank() throws {
        let last = URL(fileURLWithPath: "/mock/folder/last.md")
        let fixture = MockedViewerWindowManager(files: [first, second, last])
        defer { fixture.closeAll() }
        let source = try makeSource(in: fixture, collapsed: false)
        let blank = fixture.manager.documentless.open(relativeTo: source.window)
        defer { blank.close() }
        let blankWindow = try #require(blank.window)
        let trailing = try #require(fixture.manager.openViewer(
            for: last, disposition: .newTab, relativeTo: blankWindow
        )?.window)

        #expect(blank.performFileSwitch(to: second).isSwitched)

        #expect(blank.fileURL?.normalizedPathKey == second.normalizedPathKey)
        #expect(source.window.tabGroup?.windows == [source.window, blankWindow, trailing])
        #expect(source.window.tabGroup?.selectedWindow === blankWindow)
        #expect(fixture.manager.controllers[second.normalizedPathKey]?.first === blank)
        #expect(fixture.manager.documentless.controllers.isEmpty)
        withExtendedLifetime(source.sidebar) {}
    }

    @Test("存在しないファイルを選んでも空タブは残る")
    func missingFileKeepsBlank() throws {
        let fixture = MockedViewerWindowManager(files: [first])
        defer { fixture.closeAll() }
        let source = try makeSource(in: fixture, collapsed: false)
        let blank = fixture.manager.documentless.open(relativeTo: source.window)
        defer { blank.close() }

        #expect(!blank.performFileSwitch(to: second).isSwitched)

        #expect(blank.fileURL == nil)
        #expect(blank.presentedTarget == .empty)
        withExtendedLifetime(source.sidebar) {}
    }

    /// フォルダーに入ってもファイルは開かない(ADR 0013 決定 5 / TASK-930.3)。空タブは空タブの
    /// まま一覧だけが移る。かつては移動先の先頭行を開き、空タブが文書に置き換わっていた(TASK-310)。
    @Test("サイドバーのフォルダ移動では、先頭がファイルでも空タブは置き換わらない", testTimeLimit())
    func navigatingToFolderWithFileKeepsBlank() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let origin = try tmp.file(named: "origin.md", contents: "fixture")
        let inner = try tmp.file(atPath: "sub/inner.md", contents: "fixture")
        // 実際の一覧は実パス(/private/var/...)を返すが、resolvingSymlinksInPath は /var へ戻すので
        // 明示して載せる。モックに無いパスは切替の失敗になる。
        let listed = URL(fileURLWithPath: "/private" + inner.path)
        let files = [origin, inner, listed]
        let fixture = MockedViewerWindowManager(files: files, directories: [inner.deletingLastPathComponent()])
        defer { fixture.closeAll() }
        let source = try #require(fixture.manager.openViewer(for: origin)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        let navigator = try #require(blank.inheritableSidebar)

        blank.fileListDidRequestNavigation(to: inner.deletingLastPathComponent())
        await navigator.awaitSettled()

        #expect(blank.fileURL == nil)
        #expect(!fixture.manager.allControllers.contains { $0.fileURL?.lastPathComponent == "inner.md" })
        #expect(navigator.fileListModel.entries.map(\.url.lastPathComponent) == ["inner.md"])
    }

    /// 文書タブはサイドバーの行を選んでも表示中のフォルダを動かさない(TASK-465)。空タブでも同じ。
    @Test("空タブのツリーで子のファイルを選ぶと、ルートと展開が保たれる", testTimeLimit())
    func switchingFromTreeKeepsRootAndExpansion() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let origin = try tmp.file(named: "origin.md", contents: "fixture")
        let inner = try tmp.file(atPath: "sub/inner.md", contents: "fixture")
        let folder = inner.deletingLastPathComponent()
        let fixture = MockedViewerWindowManager(files: [origin, inner], directories: [folder])
        defer { fixture.closeAll() }
        fixture.displayDefaults.record { $0.layoutMode = .tree }
        let source = try #require(fixture.manager.openViewer(for: origin)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        let navigator = try #require(blank.inheritableSidebar)
        await navigator.awaitSettled()
        navigator.expandFolder(folder.normalizedPathKey, at: folder)
        await navigator.awaitSettled()
        let root = navigator.fileListModel.currentDirectory.normalizedPathKey

        blank.switchFile(to: inner)

        await blank.sidebar.awaitSettled()
        #expect(blank.fileListModel.currentDirectory.normalizedPathKey == root)
        #expect(blank.fileListModel.rootDirectory.normalizedPathKey == root)
        #expect(blank.sidebar.expandedFolderURLs[folder.normalizedPathKey] != nil)
        #expect(blank.fileListModel.selection?.normalizedPathKey == inner.normalizedPathKey)
    }

    /// 今の一覧から選べないファイルは、文書タブと同じ規則で追う。ツリーの閉じたフォルダの中なら
    /// ルートを保ってフォルダを開き(TASK-708)、一覧の外ならファイルの親へ移る。
    @Test("空タブの一覧から選べないファイルを開くと、文書タブと同じくツリーで開くか親へ移る", testTimeLimit(), arguments: [false, true])
    func unreachableFileFollowsDocumentRule(outsideFolder: Bool) async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let origin = try tmp.file(named: "origin.md", contents: "fixture")
        let inner = try tmp.file(atPath: "sub/inner.md", contents: "fixture")
        let elsewhere = try TempDir()
        defer { withExtendedLifetime(elsewhere) {} }
        let outside = try elsewhere.file(named: "outside.md", contents: "fixture")
        let target = outsideFolder ? outside : inner
        let fixture = MockedViewerWindowManager(
            files: [origin, inner, outside], directories: [inner.deletingLastPathComponent()]
        )
        defer { fixture.closeAll() }
        fixture.displayDefaults.record { $0.layoutMode = .tree }
        let source = try #require(fixture.manager.openViewer(for: origin)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        await blank.inheritableSidebar?.awaitSettled()
        let root = blank.fileListModel.currentDirectory.normalizedPathKey

        blank.switchFile(to: target)

        await blank.sidebar.awaitSettled()
        let expected = outsideFolder ? target.deletingLastPathComponent().normalizedPathKey : root
        #expect(blank.fileListModel.currentDirectory.normalizedPathKey == expected)
        #expect(blank.fileListModel.selection?.normalizedPathKey == target.normalizedPathKey)
    }

    /// 展開と一覧の採取が文書タブに限られていると、空タブを挟んだだけで失われる。
    @Test("空タブからの引き継ぎの束に一覧と展開が入る")
    func seedReadsBlankTabSidebar() throws {
        let fixture = MockedViewerWindowManager(files: [first])
        defer { fixture.closeAll() }
        let source = try makeSource(in: fixture, collapsed: false)
        let blank = fixture.manager.documentless.open(relativeTo: source.window)
        defer { blank.close() }
        let navigator = try #require(blank.inheritableSidebar)
        let folder = first.deletingLastPathComponent().appendingPathComponent("sub", isDirectory: true)
        navigator.expandFolder(folder.normalizedPathKey, at: folder)

        let seed = SidebarInheritance.seed(from: blank.window, opensAsTab: true)

        #expect(seed.expansion[folder.normalizedPathKey] == folder)
        withExtendedLifetime(source.sidebar) {}
    }
}
