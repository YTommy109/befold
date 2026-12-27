import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// ボタンのツールチップに添えるショートカットが、メインメニューの定義から引かれること(TASK-969)。
@Suite(testTimeLimit())
@MainActor
struct ButtonCommandTests {
    private let fixture = MainMenuFixture()

    /// 対応するメニュー項目が消えたり、アクションが変わったりすると nil になって落ちる。
    @Test("対象のボタンすべてに、メニューのショートカットが見つかる", arguments: [
        (ButtonCommand.back, "⌘["), (.forward, "⌘]"),
        (.lineNumbers, "⌘L"), (.rendered, "⌘1"), (.source, "⌘2"),
        (.diff, "⌘3"), (.diffLayout, "⌘\\"), (.bookmark, "⌘D"),
        (.sidebarTreeLayout, "⌃⌘T"), (.changedFilesOnly, "⌃⌘G"),
        (.findNext, "⌘G"), (.findPrevious, "⇧⌘G"),
    ])
    func everyCommandResolvesToMenuShortcut(command: ButtonCommand, key: String) {
        #expect(command.shortcut(in: fixture.menu()) == key)
    }

    @Test("上の対応表は全ケースを網羅している")
    func everyCaseHasShortcut() {
        let menu = fixture.menu()
        for command in ButtonCommand.allCases {
            #expect(command.shortcut(in: menu) != nil, "\(command)")
        }
    }

    @Test("メニューのキーを変えるとツールチップも変わる")
    func tooltipFollowsMenuDefinition() throws {
        let menu = fixture.menu()
        #expect(ButtonCommand.lineNumbers.tooltip("行番号を表示", in: menu) == "行番号を表示 (⌘L)")

        let item = try #require(
            menu.items.compactMap(\.submenu).flatMap(\.items)
                .first { $0.action == #selector(ViewerWindowController.toggleLineNumbers(_:)) }
        )
        item.keyEquivalent = "j"
        item.keyEquivalentModifierMask = [.command, .option]
        #expect(ButtonCommand.lineNumbers.tooltip("行番号を表示", in: menu) == "行番号を表示 (⌥⌘J)")

        item.keyEquivalent = ""
        #expect(ButtonCommand.lineNumbers.tooltip("行番号を表示", in: menu) == "行番号を表示")
    }

    @Test("ショートカットの無いサイドバーのボタンには対応するコマンドが無い")
    func sidebarControlsMapToCommands() {
        #expect(SidebarHeaderControl.Kind.layoutMode.command == .sidebarTreeLayout)
        #expect(SidebarHeaderControl.Kind.changedFilesOnly.command == .changedFilesOnly)
        #expect(SidebarHeaderControl.Kind.filter.command == nil)
        #expect(SidebarHeaderControl.Kind.overflow.command == nil)
    }

    /// キーが出るのはツールチップだけ。読み上げのラベルと » メニューの項目名は機能名のまま。
    @Test("ツールバーはツールチップにだけショートカットを添える")
    func toolbarShowsShortcutOnlyInTooltip() throws {
        let app = NSApplication.shared
        let previousMenu = app.mainMenu
        app.mainMenu = fixture.menu()
        defer { app.mainMenu = previousMenu }
        let controller = ViewerWindowControllerFixture(
            file: URL(fileURLWithPath: "/mock/a.swift"), contents: "let x = 1", prefix: "ButtonCommandTests"
        ).controller
        defer { controller.close() }
        let items = try #require(controller.window?.toolbar?.items)

        for (identifier, key) in [
            ("historyBack", "⌘["), ("historyForward", "⌘]"), ("lineNumbers", "⌘L"),
            ("diff", "⌘3"), ("diffLayout", "⌘\\"), ("bookmark", "⌘D"),
        ] {
            let item = try #require(items.first { $0.itemIdentifier == .init(identifier) })
            #expect(item.toolTip?.hasSuffix(" (\(key))") == true, "\(identifier)")
            #expect(item.menuFormRepresentation?.title.contains(key) == false, "\(identifier)")
            // 区画のボタンは中のセル、履歴のボタンはビュー自身がラベルを持つ。どちらもキーを含まない。
            #expect(item.view?.accessibilityLabel()?.contains(key) != true, "\(identifier)")
        }

        let segments = try #require(
            items.first { $0.itemIdentifier == .init("modeToggle") }?.view as? NSSegmentedControl
        )
        #expect(segments.toolTip(forSegment: 0)?.hasSuffix(" (⌘1)") == true)
        #expect(segments.toolTip(forSegment: 1)?.hasSuffix(" (⌘2)") == true)
    }
}
