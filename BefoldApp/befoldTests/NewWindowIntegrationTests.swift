import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

/// 「新しいウィンドウ」(⌘N)の窓(TASK-963)。URL 解決は実ファイルシステムを通す。
@Suite
@MainActor
struct NewWindowIntegrationTests {
    /// 手前にある文書の無い窓の種類。
    enum Front: CaseIterable {
        case newWindow, newWindowShowingFolder, newWindowWithAddedTab
        case blankTab, blankWithoutOrigin, folder, tabAddedToNewWindow

        /// 別の窓で開いているファイルを、既存の窓を出さずに自分の中で開くか。
        var opensInPlace: Bool {
            switch self {
            case .newWindow, .newWindowShowingFolder, .newWindowWithAddedTab: true
            case .blankTab, .blankWithoutOrigin, .folder, .tabAddedToNewWindow: false
            }
        }
    }

    /// 実ファイルとその窓の台帳。`origin` は手前の文書、`elsewhere` は別の窓で開いているファイル。
    private struct Fixture {
        let tmp: TempDir
        let origin: URL
        let elsewhere: URL
        let windows: MockedViewerWindowManager

        @MainActor
        init() throws {
            tmp = try TempDir()
            origin = try tmp.file(named: "origin.md", contents: "fixture")
            elsewhere = try tmp.file(named: "elsewhere.md", contents: "fixture")
            windows = MockedViewerWindowManager(files: [origin, elsewhere], directories: [tmp.url])
        }

        @MainActor var documentless: DocumentlessWindows {
            windows.manager.documentless
        }

        @MainActor
        func opener(front: ViewerWindowController) -> DocumentOpener {
            DocumentOpener(windowManager: windows.manager, activeViewer: { front })
        }

        @MainActor
        func makeFront(_ front: Front, from source: NSWindow) -> ViewerWindowController {
            switch front {
            case .newWindow:
                return documentless.openWindow(relativeTo: source)
            case .newWindowShowingFolder:
                let window = documentless.openWindow(relativeTo: source)
                window.fileListDidSelectFolder(tmp.url)
                return window
            case .newWindowWithAddedTab:
                let window = documentless.openWindow(relativeTo: source)
                documentless.open(relativeTo: window.window)
                return window
            case .blankTab:
                return documentless.open(relativeTo: source)
            case .blankWithoutOrigin:
                return documentless.open(relativeTo: nil)
            case .folder:
                return documentless.openFolder(
                    tmp.url, options: CLIOpenOptions(), disposition: .currentTab, relativeTo: nil
                )
            case .tabAddedToNewWindow:
                return documentless.open(relativeTo: documentless.openWindow(relativeTo: source).window)
            }
        }
    }

    // MARK: - ブックマーク・Open Recent

    @Test(
        "別の窓で開いているファイルを記憶済みのリストから選ぶと、⌘N の窓だけがその中で開く",
        testTimeLimit(), arguments: Front.allCases
    )
    func onlyNewWindowOpensInPlace(front: Front) async throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let manager = fixture.windows.manager
        manager.openViewer(for: fixture.elsewhere, disposition: .newWindow)
        let source = try #require(manager.openViewer(for: fixture.origin, disposition: .newWindow)?.window)
        let window = fixture.makeFront(front, from: source)

        await fixture.opener(front: window).openViewer(for: fixture.elsewhere).value

        #expect(manager.controllers(showing: fixture.elsewhere).count == (front.opensInPlace ? 2 : 1))
        #expect((window.fileURL != nil) == front.opensInPlace)
    }

    @Test("どこにも開いていないファイルは、⌘N の窓の中で開く", testTimeLimit())
    func unopenedFileOpensInNewWindow() async throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let window = fixture.documentless.openWindow(relativeTo: nil)

        await fixture.opener(front: window).openViewer(for: fixture.elsewhere).value

        #expect(window.fileURL?.normalizedPathKey == fixture.elsewhere.normalizedPathKey)
        #expect(fixture.windows.manager.controllers.count == 1)
    }

    /// 同じ窓の別のタブで開いていれば、そのタブを選ぶ。Quick Open は手前のタブで開く規則のまま。
    @Test(
        "同じ窓のタブで開いているファイルは、記憶済みのリストからならそのタブを選び、Quick Open なら中で開く",
        testTimeLimit(), arguments: [true, false], [true, false]
    )
    func fileInSiblingTabIsSelected(fromRecent: Bool, alsoElsewhere: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let manager = fixture.windows.manager
        if alsoElsewhere { manager.openViewer(for: fixture.elsewhere, disposition: .newWindow) }
        let window = fixture.documentless.openWindow(relativeTo: nil)
        let added = fixture.documentless.open(relativeTo: window.window)
        let addedWindow = try #require(added.window)
        manager.openViewer(for: fixture.elsewhere, disposition: .currentTab, relativeTo: addedWindow)
        let before = manager.controllers(showing: fixture.elsewhere).count
        try ViewerTabGrouping.selectTab(#require(window.window))
        let opener = fixture.opener(front: window)

        await (fromRecent ? opener.openViewer(for: fixture.elsewhere) : opener.openInActiveTab(fixture.elsewhere))
            .value

        #expect((window.fileURL == nil) == fromRecent)
        #expect((addedWindow.tabGroup?.selectedWindow === addedWindow) == fromRecent)
        #expect(manager.controllers(showing: fixture.elsewhere).count == (fromRecent ? before : before + 1))
    }

    /// 2 回目の扱いを、窓に文書が入った後に決めると、別の窓の古いタブが前面に出る。窓の数では
    /// 見えないので、ファイルを選択されていないタブに置き、そのグループの選択が動かないことで測る。
    @Test("⌘N の窓で同じ項目を続けて選んでも、窓が増えず、別の窓のタブも選ばれない", testTimeLimit())
    func repeatedOpenStaysInNewWindow() async throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let manager = fixture.windows.manager
        let source = try #require(manager.openViewer(for: fixture.origin)?.window)
        manager.openViewer(for: fixture.elsewhere, disposition: .newTab, relativeTo: source)
        #expect(source.tabGroup?.selectedWindow === source)
        let window = fixture.documentless.openWindow(relativeTo: source)
        let opener = fixture.opener(front: window)

        let first = opener.openViewer(for: fixture.elsewhere)
        let second = opener.openViewer(for: fixture.elsewhere)
        await first.value
        await second.value

        #expect(source.tabGroup?.selectedWindow === source)
        #expect(window.fileURL?.normalizedPathKey == fixture.elsewhere.normalizedPathKey)
        #expect(manager.controllers(showing: fixture.elsewhere).count == 2)
    }

    @Test("⌘N の窓に文書が入った後は、別の窓で開いているファイルの既存の窓を出す", testTimeLimit())
    func filledNewWindowFollowsDocumentRule() async throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let manager = fixture.windows.manager
        manager.openViewer(for: fixture.elsewhere, disposition: .newWindow)
        let window = fixture.documentless.openWindow(relativeTo: nil)
        window.switchFile(to: fixture.origin)

        await fixture.opener(front: window).openViewer(for: fixture.elsewhere).value

        #expect(window.fileURL?.normalizedPathKey == fixture.origin.normalizedPathKey)
        #expect(manager.controllers(showing: fixture.elsewhere).count == 1)
        #expect(manager.controllers.count == 2)
    }

    // MARK: - 独立した窓

    @Test("⌘N の窓は手前の窓のタブに入らず、その窓からの ⌘T はタブになる")
    func newWindowStandsAloneAndAcceptsTabs() throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let source = try #require(fixture.windows.manager.openViewer(for: fixture.origin)?.window)

        let window = try #require(fixture.documentless.openWindow(relativeTo: source).window)

        #expect(ViewerTabGrouping.tabWindows(of: source) == [source])
        #expect(ViewerTabGrouping.tabWindows(of: window) == [window])
        let added = try #require(fixture.documentless.open(relativeTo: window).window)
        #expect(ViewerTabGrouping.tabWindows(of: window) == [window, added])
    }

    /// システム設定「書類をタブで開く: 常に」では、AppKit が表示の時点で既存の窓のタブへ入れうる
    /// (`ViewerTabGrouping.withoutAutomaticTabbing`)。その設定はテスト中に差し替えられないので、表示された瞬間に自動のタブ化が止まっているかを測る。
    @Test("⌘N の窓を表示する間だけ自動のタブ化を止め、元の値へ戻す", arguments: [true, false])
    func suppressesAutomaticTabbingWhileShowing(original: Bool) throws {
        let saved = NSWindow.allowsAutomaticWindowTabbing
        defer { NSWindow.allowsAutomaticWindowTabbing = saved }
        NSWindow.allowsAutomaticWindowTabbing = original
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let manager = fixture.windows.manager
        var atShow: [Bool] = []
        var observations: [NSKeyValueObservation] = []
        let documentless = DocumentlessWindows(
            makeController: { manager.makeDocumentlessController(opening: $0, options: $1, inheriting: $2) },
            register: { controller in
                manager.register(controller)
                guard let window = controller.window else { return }
                observations.append(window.observe(\.isVisible, options: [.new]) { _, change in
                    guard change.newValue == true else { return }
                    MainActor.assumeIsolated { atShow.append(NSWindow.allowsAutomaticWindowTabbing) }
                })
            },
            allControllers: { manager.controllers }
        )

        documentless.openWindow(relativeTo: nil)
        // 表示の通知は 1 回の表示で複数回届くので、値だけを見る。
        #expect(Set(atShow) == [false])
        #expect(NSWindow.allowsAutomaticWindowTabbing == original)

        atShow = []
        documentless.open(relativeTo: nil)
        #expect(Set(atShow) == [original])
        withExtendedLifetime(observations) {}
    }

    // MARK: - サイドバー

    @Test(
        "⌘N の窓は手前の窓のフォルダーと展開を引き継ぎ、開閉は保存値から始める",
        testTimeLimit(), arguments: [true, false]
    )
    func inheritsFolderButNotCollapse(savedCollapsed: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        fixture.windows.sidebarCollapseDefaults.record(savedCollapsed)
        fixture.windows.displayDefaults.record { $0.layoutMode = .tree }
        let source = try #require(fixture.windows.manager.openViewer(for: fixture.origin))
        source.sidebarCollapsible?.setSidebarCollapsed(!savedCollapsed)
        // 展開は、起点の一覧が届いているときにだけ引き継がれる。
        await source.sidebar.awaitSettled()
        let sub = fixture.tmp.url.appendingPathComponent("sub", isDirectory: true)
        source.sidebar.expandFolder(sub.normalizedPathKey, at: sub)

        let window = fixture.documentless.openWindow(relativeTo: source.window)

        #expect(window.fileListModel.currentDirectory.normalizedPathKey == fixture.tmp.url.normalizedPathKey)
        #expect(window.sidebar.expandedFolderURLs[sub.normalizedPathKey] != nil)
        #expect(window.sidebarCollapsible?.resolvedSidebarCollapsed == savedCollapsed)
    }

    @Test("手前に窓が無いときとスライド窓のときは、ホームからサイドバーを畳んで始める", arguments: [true, false])
    func startsAtHomeWithoutSidebarOrigin(fromSlide: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        fixture.windows.sidebarCollapseDefaults.record(false)
        let manager = fixture.windows.manager
        let slide = fromSlide ? manager.openViewer(for: fixture.origin, disposition: .slide)?.window : nil

        let window = fixture.documentless.openWindow(relativeTo: slide)

        #expect(window.fileListModel.currentDirectory.normalizedPathKey == manager.shared.home.normalizedPathKey)
        #expect(window.sidebarCollapsible?.resolvedSidebarCollapsed == true)
        let shown = try #require(window.window)
        #expect(ViewerTabGrouping.tabWindows(of: shown) == [shown])
    }

    // MARK: - タイトル

    @Test("空の間のタイトルは、⌘N の窓が「新しいウィンドウ」、⌘T の空タブが「新しいタブ」", arguments: [true, false])
    func emptyTitleTellsWindowFromTab(hasOrigin: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let source = hasOrigin ? fixture.windows.manager.openViewer(for: fixture.origin)?.window : nil

        let window = fixture.documentless.openWindow(relativeTo: source)
        let tab = fixture.documentless.open(relativeTo: source)

        #expect(window.window?.title == String(localized: "menu.file.newWindow", bundle: .l10n))
        #expect(tab.window?.title == String(localized: "menu.file.newTab", bundle: .l10n))
    }

    @Test("⌘N の窓で出していたフォルダーが消えると、タイトルが「新しいウィンドウ」へ戻る")
    func vanishedFolderRestoresNewWindowTitle() throws {
        let fixture = try Fixture()
        defer { fixture.windows.closeAll() }
        let folder = fixture.tmp.url.appendingPathComponent("listed", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let window = fixture.documentless.openWindow(relativeTo: nil)
        window.fileListDidSelectFolder(folder)
        #expect(window.window?.title == "listed")
        try FileManager.default.removeItem(at: folder)

        window.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))

        #expect(window.presentedTarget == .empty)
        #expect(window.window?.title == String(localized: "menu.file.newWindow", bundle: .l10n))
    }
}
