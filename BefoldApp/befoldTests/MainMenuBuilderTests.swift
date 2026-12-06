import AppKit
@testable import befold
import Testing

@Suite
@MainActor
struct MainMenuBuilderTests {
    private let fixture = MainMenuFixture()

    /// 並び順そのものを固定する。ブックマークは View と Window のあいだ(TASK-535)。
    @Test("トップレベルは App/File/Edit/View/Bookmarks/Window/Help の 7 メニュー")
    func topLevelMenusArePresent() {
        let mainMenu = fixture.menu()

        // 先頭のアプリメニューだけ NSMenu のタイトルが空。
        let titles = mainMenu.items.compactMap(\.submenu?.title)
        #expect(titles == [
            "",
            fixture.localizedTitle("menu.file.title"),
            fixture.localizedTitle("menu.edit.title"),
            fixture.localizedTitle("menu.view.title"),
            fixture.localizedTitle("menu.bookmarks.title"),
            fixture.localizedTitle("menu.window.title"),
            fixture.localizedTitle("menu.help.title"),
        ])
    }

    /// ブックマークをトップレベルへ出したので、File に残る記憶済みリストは履歴 2 つだけ
    /// (手で登録するブックマークと、勝手に溜まる履歴を同じ場所に置かない。TASK-535)。
    @Test("File メニューの記憶済みリストは履歴 2 つで、Bookmarks を含まない")
    func fileMenuListsHistoriesOnly() throws {
        let file = try #require(fixture.submenu(titledKey: "menu.file.title"))

        let recentIndex = try #require(file.items.firstIndex {
            $0.submenu?.title == fixture.localizedTitle("menu.file.openRecent")
        })
        let recentRepositoriesIndex = try #require(file.items.firstIndex {
            $0.submenu?.title == fixture.localizedTitle("menu.file.recentRepositories")
        })
        #expect(recentRepositoriesIndex == recentIndex + 1)
        // 「開くコマンド」群とは区切り線で分かれ、リスト群の直後も区切り線で閉じる。
        #expect(file.items[recentIndex - 1].isSeparatorItem)
        #expect(file.items[recentRepositoriesIndex + 1].isSeparatorItem)
        #expect(!file.items.contains {
            $0.submenu?.title == fixture.localizedTitle("menu.bookmarks.title")
        })
    }

    @Test("Bookmarks メニューに一覧の delegate が設定される")
    func bookmarksMenuHasDelegate() throws {
        // NSMenu.delegate は weak のため、フィクスチャに強参照を持たせて識別する。
        let delegate = MainMenuFixture.StubMenuDelegate()
        let injectedFixture = MainMenuFixture(bookmarksMenuDelegate: delegate)

        let bookmarks = try #require(injectedFixture.submenu(titledKey: "menu.bookmarks.title"))
        #expect(bookmarks.delegate === delegate)
    }

    @Test("File メニューに Recent Repositories サブメニューがある")
    func fileMenuHasRecentRepositoriesSubmenu() throws {
        // NSMenu.delegate は weak のため、フィクスチャに強参照を持たせて識別する
        // (build() 呼び出し中だけの参照だと、代入直後に解放されて nil になる)。
        let delegate = MainMenuFixture.StubMenuDelegate()
        let injectedFixture = MainMenuFixture(recentRepositoriesMenuDelegate: delegate)
        let file = try #require(injectedFixture.submenu(titledKey: "menu.file.title"))

        let recentRepositoriesItem = try #require(file.items.first {
            $0.submenu?.title == injectedFixture.localizedTitle("menu.file.recentRepositories")
        })
        #expect(recentRepositoriesItem.submenu?.delegate === delegate)
    }

    @Test("Edit メニューに Copy(⌘C) と Select All(⌘A) がある")
    func editMenuEnablesCopyAndSelectAll() throws {
        let edit = try #require(fixture.submenu(titledKey: "menu.edit.title"))

        let copy = try #require(edit.items.first { $0.action == #selector(NSText.copy(_:)) })
        #expect(copy.keyEquivalent == "c")
        let selectAll = try #require(edit.items.first { $0.action == #selector(NSText.selectAll(_:)) })
        #expect(selectAll.keyEquivalent == "a")
    }

    @Test("View メニューにズームとフルスクリーンがある")
    func viewMenuHasZoomAndFullScreen() throws {
        let view = try #require(fixture.submenu(titledKey: "menu.view.title"))

        #expect(view.items.contains { $0.action == #selector(ViewerWindowController.zoomIn(_:)) })
        #expect(view.items.contains { $0.action == #selector(ViewerWindowController.zoomOut(_:)) })
        #expect(view.items.contains { $0.action == #selector(ViewerWindowController.resetZoom(_:)) })
        let fullScreen = try #require(
            view.items.first { $0.action == #selector(NSWindow.toggleFullScreen(_:)) }
        )
        #expect(fullScreen.keyEquivalentModifierMask == [.control, .command])
    }

    /// メニュー項目が期待するセレクタ・ショートカットキー・修飾キーを持つこと。
    /// modifiers が nil のケース(Print)は元テストどおり修飾キーを検証しない。
    @Test(arguments: [
        (
            submenuKey: "menu.view.title",
            selector: #selector(NSSplitViewController.toggleSidebar(_:)),
            key: "s", modifiers: NSEvent.ModifierFlags?.some([.command])
        ), // View メニューに Toggle Sidebar(⌘S) がある
        (
            submenuKey: "menu.view.title",
            selector: #selector(ViewerWindowController.goBack(_:)),
            key: "[", modifiers: NSEvent.ModifierFlags?.some(.command)
        ), // View メニューに Back(⌘[) がある
        (
            submenuKey: "menu.view.title",
            selector: #selector(ViewerWindowController.goForward(_:)),
            key: "]", modifiers: NSEvent.ModifierFlags?.some(.command)
        ), // View メニューに Forward(⌘]) がある
        (
            submenuKey: "menu.view.title",
            selector: #selector(ViewerWindowController.toggleLineNumbers(_:)),
            key: "l", modifiers: NSEvent.ModifierFlags?.some(.command)
        ), // View メニューに Toggle Line Numbers(⌘L) がある
        (
            submenuKey: "menu.view.title",
            selector: #selector(AppDelegate.toggleHiddenFiles(_:)),
            key: "h", modifiers: NSEvent.ModifierFlags?.some([.command, .control])
        ), // View メニューに Show Hidden Files(⌘⌃H) がある
        (
            submenuKey: "menu.file.title",
            selector: #selector(AppDelegate.showQuickOpen(_:)),
            key: "p", modifiers: NSEvent.ModifierFlags?.some(.command)
        ), // File メニューに Quick Open(⌘P) がある
        (
            submenuKey: "menu.file.title",
            selector: #selector(ViewerWindowController.printDocument(_:)),
            key: "p", modifiers: NSEvent.ModifierFlags?.some([.command, .shift])
        ), // Quick Open に ⌘P を譲り、Print は ⇧⌘P へ移した
    ])
    func menuItemHasKeyEquivalent(
        submenuKey: String, selector: Selector, key: String, modifiers: NSEvent.ModifierFlags?
    ) throws {
        let menu = try #require(fixture.submenu(titledKey: String.LocalizationValue(submenuKey)))

        let item = try #require(menu.items.first { $0.action == selector })
        #expect(item.keyEquivalent == key)
        if let modifiers {
            #expect(item.keyEquivalentModifierMask == modifiers)
        }
    }

    /// 「変更されたファイルのみ表示」は常に View メニューへ出る(TASK-187 でゲートを撤去)。
    @Test("View メニューに「変更されたファイルのみ表示」が ⌃⌘G で出る")
    func viewMenuHasChangedFilesOnlyItem() throws {
        let view = try #require(fixture.submenu(titledKey: "menu.view.title"))

        let item = try #require(
            view.items.first { $0.action == #selector(AppDelegate.toggleChangedFilesOnly(_:)) }
        )
        #expect(item.keyEquivalent == "g")
        #expect(item.keyEquivalentModifierMask == [.command, .control])
    }

    /// サイドバーのツリー表示は常に出る(TASK-187 でゲートを撤去)。⌃⌘T は他のサイドバー項目
    /// (⌃⌘H / ⌃⌘G)と同じ ⌃⌘ 系に揃えてある(TASK-409)。
    @Test("View メニューのサイドバー項目にツリー表示が ⌃⌘T で出る")
    func sidebarItemsIncludeTreeLayout() throws {
        let menu = NSMenu()
        MainMenuBuilder.addSidebarItems(to: menu)

        let item = try #require(
            menu.items.first { $0.action == #selector(AppDelegate.toggleSidebarTreeLayout(_:)) }
        )
        #expect(item.keyEquivalent == "t")
        #expect(item.keyEquivalentModifierMask == [.command, .control])
    }

    /// View メニュー内でキー等価(キー + 修飾キー)が重複していない。
    /// ツリー表示の ⌃⌘T が既存の ⌃⌘H / ⌃⌘G / ⌃⌘F / ⌘S / ⌘[ / ⌘] と衝突していないことを、
    /// 個別比較ではなくメニュー全体の重複検査で担保する。
    @Test("View メニューのキー等価は重複しない")
    func viewMenuShortcutsAreUnique() throws {
        let view = try #require(MainMenuBuilder.makeViewMenuItem().submenu)

        let shortcuts = view.items
            .filter { !$0.keyEquivalent.isEmpty }
            .map { "\($0.keyEquivalentModifierMask.rawValue):\($0.keyEquivalent)" }
        #expect(Set(shortcuts).count == shortcuts.count)
    }

    /// 表示の側の選択(⌘1 / ⌘2)・差分のオン・オフ(⌘3)・レイアウト切替(⌘\\)。
    /// 側の並びと個数は ModeSegments.all が決める(TASK-934 で ⌘4 は無くなった)。
    @Test("View メニューは ⌘1 / ⌘2 で側、⌘3 で差分のオン・オフ、⌘\\ で差分レイアウト")
    func viewMenuHasDisplayModeItems() throws {
        let view = try #require(fixture.submenu(titledKey: "menu.view.title"))

        let modeItems = view.items.filter {
            $0.action == #selector(ViewerWindowController.selectDisplayMode(_:))
        }
        #expect(modeItems.map { "\($0.tag):\($0.keyEquivalent)" } == ["1:1", "2:2"])
        #expect(modeItems.compactMap { ModeSegments.side(menuItemTag: $0.tag) } == [.rendered, .source])
        #expect(modeItems.allSatisfy { $0.keyEquivalentModifierMask == [.command] })

        let diff = try #require(view.items.first { $0.action == #selector(ViewerWindowController.toggleDiff(_:)) })
        #expect(diff.keyEquivalent == "3")
        #expect(diff.keyEquivalentModifierMask == [.command])
        #expect(!view.items.contains { $0.keyEquivalent == "4" && $0.keyEquivalentModifierMask == [.command] })

        let layout = try #require(
            view.items.first { $0.action == #selector(ViewerWindowController.toggleDiffLayout(_:)) }
        )
        #expect(layout.keyEquivalent == "\\")
        #expect(layout.keyEquivalentModifierMask == [.command])
    }

    /// 比較基準の項目が View メニューに全種類並び、実行時に窓の `selectComparisonTarget` へ届く
    /// 配線であること(TASK-679)。タグが基準を運ぶので、並びと個数は `allCases` が決める。
    @Test("View メニューに比較基準の項目が基準ごとに並ぶ")
    func viewMenuListsComparisonTargets() throws {
        let view = try #require(fixture.submenu(titledKey: "menu.view.title"))
        let parent = try #require(view.items.first {
            $0.title == String(localized: "menu.view.comparisonTarget", bundle: .l10n)
        })
        let items = try #require(parent.submenu).items
        #expect(items.map(\.tag) == GitComparisonTarget.allCases.map(ComparisonTargetPresentation.menuItemTag(for:)))
        for item in items {
            #expect(item.action == #selector(ViewerWindowController.selectComparisonTarget(_:)))
            #expect(item.target == nil)
        }
    }

    /// 差分が ⌘3 へ移ったので ⌘D は空き、ブックマークはビルド種別によらず ⌘D に固定される。
    /// 以前は差分ゲートに応じて ⌘B / ⌘D を切り替えていたが、その分岐は撤去した(TASK-356)。
    /// 置き場は View からトップレベルの Bookmarks へ移した(TASK-535)。
    @Test("ブックマークのキーはビルド種別によらず ⌘D で、View には残らない")
    func bookmarksMenuAlwaysUsesCommandD() throws {
        let bookmarks = try #require(fixture.submenu(titledKey: "menu.bookmarks.title"))
        let toggle = #selector(ViewerWindowController.toggleBookmark(_:))

        let item = try #require(bookmarks.items.first { $0.action == toggle })
        #expect(item.keyEquivalent == "d")
        #expect(item.keyEquivalentModifierMask == .command)
        #expect(BookmarkShortcut.keyEquivalent == "d")
        #expect(BookmarkShortcut.displayName == "⌘D")

        let view = try #require(fixture.submenu(titledKey: "menu.view.title"))
        #expect(!view.items.contains { $0.action == toggle })
    }

    @Test("Window メニューにタブ操作項目がある")
    func windowMenuHasTabItems() throws {
        let window = try #require(fixture.submenu(titledKey: "menu.window.title"))

        #expect(window.items.contains { $0.action == #selector(NSWindow.selectNextTab(_:)) })
        #expect(window.items.contains { $0.action == #selector(NSWindow.selectPreviousTab(_:)) })
        #expect(window.items.contains { $0.action == #selector(NSWindow.moveTabToNewWindow(_:)) })
        #expect(window.items.contains { $0.action == #selector(NSWindow.mergeAllWindows(_:)) })
    }

    @Test("Help メニューが NSApp.helpMenu に登録される")
    func helpMenuIsRegistered() throws {
        let help = try #require(fixture.submenu(titledKey: "menu.help.title"))

        #expect(NSApp.helpMenu === help)
        #expect(help.items.contains { $0.action == #selector(AppDelegate.openHelp(_:)) })
    }

    /// ショートカットは割り当てない。割り当てると Help > キーボードショートカット一覧
    /// (MenuShortcutCatalog)に載り、既存の一覧の内容が変わってしまう(TASK-479)。
    @Test("Help メニューに GitHub Issues 項目があり、ショートカットを持たない")
    func helpMenuHasGitHubIssuesItem() throws {
        let help = try #require(fixture.submenu(titledKey: "menu.help.title"))

        let issues = try #require(
            help.items.first { $0.action == #selector(AppDelegate.openGitHubIssues(_:)) }
        )
        #expect(issues.title == fixture.localizedTitle("menu.help.githubIssues"))
        #expect(issues.keyEquivalent.isEmpty)
    }

    /// 設定は dev 限定のフィーチャーゲートを外して stable でも常に出す(TASK-184)。
    @Test("App メニューに Settings…(⌘,) 項目がビルド種別に関わらずある")
    func appMenuHasSettingsItem() throws {
        let mainMenu = fixture.menu()
        let appMenu = try #require(mainMenu.items.first?.submenu)

        let settings = try #require(
            appMenu.items.first { $0.action == #selector(AppDelegate.showSettings(_:)) }
        )
        #expect(settings.title == fixture.localizedTitle("menu.app.settings"))
        #expect(settings.keyEquivalent == ",")
        #expect(settings.keyEquivalentModifierMask == [.command])
    }

    @Test("App メニューに Install CLI 項目がある")
    func appMenuHasInstallCLIItem() throws {
        let mainMenu = fixture.menu()
        let appMenu = try #require(mainMenu.items.first?.submenu)

        let installItem = try #require(
            appMenu.items.first { $0.action == #selector(AppDelegate.installCLI(_:)) }
        )
        #expect(installItem.title == fixture.localizedTitle("menu.app.installCLI"))
    }

    /// ジャンプの種類は排他で同時に 1 つしか使えないので、項目も 1 つ(TASK-485.28)。
    /// ゲート閉で項目を構築しないことを見ていたテストは、ゲート撤去(TASK-485.16)で
    /// 担保する対象ごと無くなったため削除した。
    @Test("Edit メニューにジャンプ項目が 1 つだけ ⇧⌘F で並ぶ")
    func editMenuHasSingleDocumentJumpItem() throws {
        let edit = try #require(fixture.submenu(titledKey: "menu.edit.title"))

        let jumpItems = edit.items.filter { $0.action == #selector(ViewerWindowController.documentJump(_:)) }
        let item = try #require(jumpItems.first)
        #expect(jumpItems.count == 1)
        #expect(item.title == fixture.localizedTitle("menu.edit.jump"))
        #expect(item.keyEquivalent == "f")
        #expect(item.keyEquivalentModifierMask == [.command, .shift])
        // 直前の Find 系とは区切り線で分かれる。
        let index = try #require(edit.items.firstIndex(of: item))
        #expect(edit.items[index - 1].isSeparatorItem)
    }

    /// `MainMenuFixture` が `NSMenu` を保持すると、その解放は
    /// スイート値を破棄するスレッド(実測では非メイン)で起きる。AppKit の
    /// `NSMenu.dealloc` はメニュー名のプロセスグローバルな登録テーブルを触るため、
    /// 並行に走ると `NSPointerArray` が壊れてテストプロセスごと abort する
    /// (TASK-525)。「フィクスチャはメニュー木を握らない」を破ったら落ちるようにする。
    @Test("フィクスチャはメニュー木を保持しない(解放をメインスレッドに閉じるため)")
    func fixtureDoesNotRetainTheMenuTree() {
        weak var builtMenu: NSMenu?
        autoreleasepool {
            let menu = fixture.menu()
            builtMenu = menu
            #expect(!menu.items.isEmpty)
        }

        #expect(builtMenu == nil)
    }
}
