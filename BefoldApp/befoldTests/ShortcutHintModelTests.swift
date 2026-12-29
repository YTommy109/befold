import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 押したボタンのショートカット表示の出し入れ(TASK-970)。ボタンからの配線は `ShortcutHintRoutingTests`。
@Suite(testTimeLimit())
@MainActor
struct ShortcutHintModelTests {
    private let fixture = MainMenuFixture()

    @Test("ツールチップと同じ文言を出し、メニューのキーに追随する")
    func showsTooltipText() throws {
        let menu = fixture.menu()
        let hint = makeShortcutHint(mainMenu: { menu })

        hint.buttonClicked(.lineNumbers, title: "行番号を表示")
        #expect(hint.text == "行番号を表示 (⌘L)")

        let item = try #require(
            menu.items.compactMap(\.submenu).flatMap(\.items)
                .first { $0.action == #selector(ViewerWindowController.toggleLineNumbers(_:)) }
        )
        item.keyEquivalent = "j"
        hint.buttonClicked(.lineNumbers, title: "行番号を表示")
        #expect(hint.text == ButtonCommand.lineNumbers.tooltip("行番号を表示", in: menu))
        #expect(hint.text == "行番号を表示 (⌘J)")
    }

    @Test("メニューにキーが無ければ出さない")
    func hidesWithoutShortcut() throws {
        let menu = fixture.menu()
        let hint = makeShortcutHint(mainMenu: { menu })
        hint.buttonClicked(.bookmark, title: "追加")
        #expect(hint.text == "追加 (⌘D)")

        let item = try #require(
            menu.items.compactMap(\.submenu).flatMap(\.items)
                .first { $0.action == #selector(ViewerWindowController.toggleLineNumbers(_:)) }
        )
        item.keyEquivalent = ""
        hint.buttonClicked(.lineNumbers, title: "行番号を表示")
        #expect(hint.text == "追加 (⌘D)")
    }

    @Test("続けて押すと最後の 1 つに置き換わり、前の消去は取り消される")
    func replacesPreviousHint() throws {
        let hint = makeShortcutHint(mainMenu: { fixture.menu() })

        hint.buttonClicked(.diff, title: "差分")
        let first = try #require(hint.dismissTask)
        hint.buttonClicked(.bookmark, title: "追加")

        #expect(hint.text == "追加 (⌘D)")
        #expect(first.isCancelled)
        #expect(hint.dismissTask?.isCancelled == false)
    }

    /// 取り消された 1 回目のタスクは、先に動いても 2 回目の表示を消さない。
    @Test("取り消された消去タスクは新しい表示を消さない")
    func cancelledDismissKeepsNewHint() async throws {
        let hint = makeShortcutHint(mainMenu: { fixture.menu() })

        hint.buttonClicked(.diff, title: "差分")
        let first = try #require(hint.dismissTask)
        hint.buttonClicked(.bookmark, title: "追加")
        // 取り消されていないと、消える時間まで待つことになる。
        try #require(first.isCancelled)
        await first.value

        #expect(hint.text == "追加 (⌘D)")
    }

    @Test("時間がたつと自動で消える")
    func dismissesAutomatically() async throws {
        let hint = makeShortcutHint(mainMenu: { fixture.menu() }, displayDuration: .zero)

        hint.buttonClicked(.diff, title: "差分")
        #expect(hint.text == "差分 (⌘3)")
        try await #require(hint.dismissTask).value

        #expect(hint.text == nil)
    }

    @Test("既定はオンで、設定の変更は作成済みの窓の次のクリックから効く")
    func followsPreferenceImmediately() {
        let storage = InMemoryKeyValueStorage()
        let setting = ShortcutHintPreference(storage: storage)
        #expect(setting.isEnabled)
        let hints = [0, 1].map { _ in makeShortcutHint(storage: storage, mainMenu: { fixture.menu() }) }

        setting.isEnabled = false
        for hint in hints {
            hint.buttonClicked(.diff, title: "差分")
            #expect(hint.text == nil)
        }

        setting.isEnabled = true
        for hint in hints {
            hint.buttonClicked(.diff, title: "差分")
            #expect(hint.text == "差分 (⌘3)")
        }
    }

    @Test("出してよい種別の窓でだけ出す", arguments: [(ViewerWindowKind.viewer, true), (.slide, false)])
    func followsWindowKind(kind: ViewerWindowKind, shows: Bool) {
        let hint = makeShortcutHint(isAllowed: kind.showsShortcutHint, mainMenu: { fixture.menu() })

        hint.buttonClicked(.findNext, title: "次へ")

        #expect((hint.text != nil) == shows)
    }

    /// ほかのテストはメニューを差し替えて渡すので、本番の配線はここだけが守る。
    /// `NSApp.mainMenu` は並行するテストと共有しているため、await を挟まずに戻す。
    @Test("本番の組み立ては、アプリのメインメニューからキーを引く")
    func productionWiringReadsApplicationMainMenu() {
        let manager = ViewerWindowManagerFactory.make(stores: AppStores(storage: InMemoryKeyValueStorage()))
        let app = NSApplication.shared
        let original = app.mainMenu
        defer { app.mainMenu = original }
        let menu = NSMenu()
        app.mainMenu = menu

        #expect(manager.shared.mainMenu() === menu)
    }
}
