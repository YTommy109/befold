import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// ボタン以外の操作と、出さない窓では、ショートカット表示が出ないこと(TASK-970)。
///
/// **同じ窓・同じモデルでボタンから出ることを先に確かめる。** キーを引くメニューが無いだけでも
/// 何も出ないため、出ないことだけを見ると配線が壊れていても通る。
@Suite(testTimeLimit())
@MainActor
struct ShortcutHintMenuTests {
    private let fixture = ShortcutHintFixture()

    /// ボタンから出ることを確かめ、表示を消した窓を返す。
    private func makeControllerProvenToShow(
        renderer: FindCountingRenderer = .init()
    ) async throws -> ViewerWindowController {
        let controller = await fixture.makeController(renderer: renderer)
        let control = try #require(fixture.toolbarItem(.init("bookmark"), in: controller).view as? NSSegmentedControl)
        control.sendAction(control.action, to: control.target)
        try #require(controller.shortcutHint.text != nil)
        controller.shortcutHint.dismiss()
        try #require(controller.shortcutHint.text == nil)
        return controller
    }

    /// `ButtonCommand` の全件について、メニューが起こす操作と、効いたことを示す値。
    /// switch に default を置かないので、ケースを足すとここがコンパイルできなくなる。
    private func performFromMenu(
        _ command: ButtonCommand, on controller: ViewerWindowController, renderer: FindCountingRenderer
    ) -> (before: String, after: String) {
        func observe(_ value: () -> some Any, _ action: () -> Void) -> (String, String) {
            let before = String(describing: value())
            action()
            return (before, String(describing: value()))
        }
        switch command {
        case .back, .forward:
            return observe({ controller.fileURL }, {
                command == .back ? controller.goBack(nil) : controller.goForward(nil)
            })
        case .rendered, .source:
            let side: ViewerDisplayMode = command == .source ? .source : .rendered
            // すでにその側にいると切り替わらないので、反対側から始める。
            controller.selectSide(toSource: !side.isSourceMode)
            let item = NSMenuItem()
            item.tag = ModeSegments.menuItemTag(for: side)
            return observe({ controller.displayMode }, { controller.selectDisplayMode(item) })
        case .lineNumbers: return observe({ controller.store.showLineNumbers }, { controller.toggleLineNumbers(nil) })
        case .diff: return observe({ controller.displayMode }, { controller.toggleDiff(nil) })
        case .diffLayout: return observe({ controller.isDiffLayoutSideBySide }, { controller.toggleDiffLayout(nil) })
        case .bookmark: return observe({ controller.isBookmarked }, { controller.toggleBookmark(nil) })
        // この 2 つの @objc は AppDelegate にあり、メインウィンドウのサイドバーへ次の 1 行を呼ぶだけ。
        // テストではメインウィンドウを作れないので、その 1 行を直接呼ぶ。
        case .sidebarTreeLayout, .changedFilesOnly:
            let change: SidebarDisplayChange =
                command == .sidebarTreeLayout ? .toggleLayoutMode : .toggleChangedFilesOnly
            return observe(
                { controller.fileListModel.display.settings }, { controller.sidebar.applyDisplayChange(change) }
            )
        case .findNext, .findPrevious:
            return observe({ [renderer.nextCalls, renderer.previousCalls] }, {
                command == .findNext ? controller.findNext(nil) : controller.findPrevious(nil)
            })
        }
    }

    @Test("メニューとショートカットキーの操作では、効いても出ない", arguments: ButtonCommand.allCases)
    func menuActionsDoNotShowHint(command: ButtonCommand) async throws {
        let renderer = FindCountingRenderer()
        let controller = try await makeControllerProvenToShow(renderer: renderer)
        defer { controller.close() }

        let (before, after) = performFromMenu(command, on: controller, renderer: renderer)

        #expect(before != after, "\(command) が効いていない")
        #expect(controller.shortcutHint.text == nil, "\(command)")
    }

    @Test("ツールバーの » メニューの項目では出ない")
    func overflowMenuItemsDoNotShowHint() async throws {
        let controller = try await makeControllerProvenToShow()
        defer { controller.close() }
        let toolbarController = try #require(controller.toolbarController)
        var tested = 0
        for spec in ViewerToolbarController.layout.compactMap(\.spec) {
            let item = try fixture.toolbarItem(spec.identifier, in: controller)
            // 構成表に無いもの(モード切替)は、AppKit が自前の項目を付けることがあるので除く。
            guard let action = spec.menuAction else { continue }
            let menuItem = try #require(item.menuFormRepresentation)
            #expect(menuItem.action == action)
            #expect(menuItem.target === toolbarController)
            _ = toolbarController.perform(action, with: menuItem)
            #expect(controller.shortcutHint.text == nil, "\(spec.identifier)")
            tested += 1
        }
        #expect(tested == 6)
    }

    /// クリックと履歴メニューは別の口を通る。メニューは 1 段の移動と限らず、キーと対応しない。
    @Test("履歴ボタンのクリックとメニューの選択は別々に届く")
    func historyMenuSelectionIsNotAClick() throws {
        var clicks = 0
        var offsets: [Int] = []
        let button = HistoryButtonView(
            systemImage: "chevron.left", accessibilityLabel: "back", primaryOffset: -1,
            onClick: { clicks += 1 }, onNavigate: { offsets.append($0) }
        )
        button.updateState(isEnabled: true, entries: [])

        try fixture.press(button, by: .click)
        #expect(clicks == 1)
        #expect(offsets.isEmpty)

        let item = NSMenuItem()
        item.tag = -2
        button.menuItemClicked(item)
        #expect(clicks == 1)
        #expect(offsets == [-2])
    }

    @Test("窓のモデルは、履歴メニューで選んだときには出さない")
    func historyMenuNavigationDoesNotShowHint() async throws {
        let controller = try await makeControllerProvenToShow()
        defer { controller.close() }
        let button = try #require(fixture.toolbarItem(.init("historyBack"), in: controller).view as? HistoryButtonView)
        let before = controller.fileURL
        let item = NSMenuItem()
        item.tag = -1

        button.menuItemClicked(item)

        #expect(controller.fileURL != before)
        #expect(controller.shortcutHint.text == nil)
    }

    @Test("スライドの窓は出さない設定のモデルを持つ")
    func slideWindowNeverShowsHint() throws {
        let manager = MockedViewerWindowManager(
            files: [fixture.file], prefix: "ShortcutHintRoutingTests",
            mainMenu: { [fixture] in fixture.mainMenu.menu() }
        )
        defer { manager.closeAll() }
        let viewer = try #require(manager.manager.openViewer(for: fixture.file))
        viewer.shortcutHint.buttonClicked(.findNext, title: "次へ")
        #expect(viewer.shortcutHint.text == "次へ (⌘G)")

        let slide = try #require(manager.manager.openViewer(for: fixture.file, disposition: .slide))
        slide.shortcutHint.buttonClicked(.findNext, title: "次へ")
        #expect(slide.shortcutHint.text == nil)
    }
}
