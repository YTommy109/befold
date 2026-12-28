import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// ボタンを押すとショートカット表示が出ること(TASK-970)。出ない側は `ShortcutHintMenuTests`。
@Suite(testTimeLimit())
@MainActor
struct ShortcutHintRoutingTests {
    private let fixture = ShortcutHintFixture()

    /// 構成表から列挙するので、ボタンを足して表示を呼び忘れると落ちる。
    @Test("ツールバーのボタンを押すと、押す前のツールチップと同じ文言が出る")
    func toolbarButtonsShowTheirTooltip() async throws {
        for spec in ViewerToolbarController.layout.compactMap(\.spec) {
            let controller = await fixture.makeController()
            defer { controller.close() }
            let item = try fixture.toolbarItem(spec.identifier, in: controller)
            #expect(controller.shortcutHint.text == nil)

            switch item.view {
            case is HistoryButtonView:
                // ツールチップの元は NSApp.mainMenu なので、ここでは同じメニューから組み直して比べる。
                let isBack = spec.identifier == ViewerToolbarController.backItemIdentifier
                let before = controller.fileURL
                try fixture.click(fixture.detachedButton(spec.identifier, in: controller))
                #expect(
                    controller.shortcutHint.text == expected(isBack ? .back : .forward, in: item),
                    "\(spec.identifier)"
                )
                #expect(controller.fileURL != before, "\(spec.identifier) で移動していない")
            case let control as NSSegmentedControl
                where spec.identifier == ViewerToolbarController.modeToggleItemIdentifier:
                for (index, command) in [ButtonCommand.rendered, .source].enumerated() {
                    let title = control.toolTip(forSegment: index)
                    control.selectedSegment = index
                    control.sendAction(control.action, to: control.target)
                    #expect(controller.shortcutHint.text == command.tooltip(plain(title), in: fixture.mainMenu.menu()))
                }
            case let control as NSSegmentedControl:
                let command = try #require(Self.toggleCommands[spec.identifier], "対応表に無いボタン: \(spec.identifier)")
                let title = expected(command, in: item)
                control.sendAction(control.action, to: control.target)
                #expect(controller.shortcutHint.text == title, "\(spec.identifier)")
            default:
                Issue.record("押し方の分からないボタン: \(spec.identifier)")
            }
        }
    }

    private static let toggleCommands: [NSToolbarItem.Identifier: ButtonCommand] = [
        ViewerToolbarController.lineNumbersItemIdentifier: .lineNumbers,
        ViewerToolbarController.diffItemIdentifier: .diff,
        ViewerToolbarController.diffLayoutItemIdentifier: .diffLayout,
        ViewerToolbarController.bookmarkItemIdentifier: .bookmark,
    ]

    /// ツールチップの機能名の部分。`NSApp.mainMenu` が別のテストで入っていても外せるようにする。
    private func plain(_ tooltip: String?) -> String {
        tooltip?.components(separatedBy: " (").first ?? ""
    }

    private func expected(_ command: ButtonCommand, in item: NSToolbarItem) -> String {
        command.tooltip(plain(item.toolTip), in: fixture.mainMenu.menu())
    }

    /// 操作のあとに読むと「隠す」になる。押す前に見えていた機能名を出す。
    @Test("機能名は押す前のもの")
    func usesTitleBeforeTheAction() async throws {
        let controller = await fixture.makeController()
        defer { controller.close() }
        #expect(!controller.store.showLineNumbers)
        let control = try #require(fixture.toolbarItem(.init("lineNumbers"), in: controller)
            .view as? NSSegmentedControl)

        control.sendAction(control.action, to: control.target)

        #expect(controller.store.showLineNumbers)
        #expect(controller.shortcutHint.text == "\(ViewerCommandTitles.lineNumbers(isShown: false)) (⌘L)")
    }

    @Test("サイドバーのボタンは、キーのあるものだけ押すと出る", arguments: [
        (SidebarHeaderControl.Kind.layoutMode, "⌃⌘T" as String?), (.changedFilesOnly, "⌃⌘G"),
        (.filter, nil), (.overflow, nil),
    ])
    func sidebarButtonsShowShortcut(kind: SidebarHeaderControl.Kind, key: String?) {
        let store = FileListViewDelegateStore()
        let spy = store.makeSpy()
        spy.shortcutHint = makeShortcutHint(mainMenu: { fixture.mainMenu.menu() })
        let model = FileListModel(currentDirectory: URL(fileURLWithPath: "/mock"), entries: [], selection: nil)
        let control = SidebarHeaderControl(
            kind: kind, systemImage: "circle", helpKey: "sidebar.more", isAccented: false
        )

        SidebarHeaderView(model: model, delegate: spy).selectControl(control)

        #expect(spy.shortcutHint.text == key.map { "\(control.title) (\($0))" })
    }

    @Test("PDF の検索バーは前へ / 次へを押すと出て、モデルを直接動かしても出ない", arguments: [
        (true, "⌘G", "viewer.pdf.find.next"), (false, "⇧⌘G", "viewer.pdf.find.previous"),
    ])
    func pdfFindButtonsShowShortcut(forward: Bool, key: String, titleKey: String) {
        let hint = makeShortcutHint(mainMenu: { fixture.mainMenu.menu() }, displayDuration: .seconds(600))
        let model = PDFFindModel(pdfViewProxy: PDFViewProxy(), caseSensitive: { false })
        let overlay = PDFFindOverlay(
            model: model, caseSensitive: false, onToggleCaseSensitive: {}, shortcutHint: hint
        )

        model.moveToNext()
        model.moveToPrevious()
        #expect(hint.text == nil)

        overlay.stepClicked(forward: forward)
        let title = String(localized: String.LocalizationValue(titleKey), bundle: .l10n)
        #expect(hint.text == "\(title) (\(key))")
    }
}
