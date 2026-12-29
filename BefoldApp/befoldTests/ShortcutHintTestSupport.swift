import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 窓を持たないテストで使う `ShortcutHintModel`。消えるまでの時間は、待たない限り消えない長さにする。
@MainActor
func makeShortcutHint(
    storage: any KeyValueStorage = InMemoryKeyValueStorage(),
    isAllowed: Bool = true,
    mainMenu: @escaping () -> NSMenu?,
    displayDuration: Duration = .seconds(600)
) -> ShortcutHintModel {
    ShortcutHintModel(
        preference: ShortcutHintPreference(storage: storage), isAllowed: isAllowed,
        mainMenu: mainMenu, displayDuration: displayDuration
    )
}

/// 前へ / 次へが本文の面へ届いた回数だけを数える面。
final class FindCountingRenderer: DocumentRendering {
    var nextCalls = 0
    var previousCalls = 0
    var isDirectHTMLMode = false
    var currentRotation: Int {
        0
    }

    func findNext() {
        nextCalls += 1
    }

    func findPrevious() {
        previousCalls += 1
    }

    func applyZoom(_: Double) {}
    func applyCodeFont(family _: String?, points _: Double?) {}
    func applyCsvNumberFormat(grouping _: Bool, negativeStyle _: CsvNegativeStyle) {}
    func changeZoom(_: ZoomChange) -> Double? {
        nil
    }

    func focusSurface() {}
    func toggleFind() {}
    func toggleJump(kind _: DocumentJumpKind) {}
    func applyJumpAvailability(_: Set<DocumentJumpKind>) {}
    func printDocument(over _: NSWindow?, jobTitle _: String) {}
    func noteRename(from _: URL, to _: URL) {}
    func rotate(byDegrees _: Int) {}
    func currentScrollPosition(_: @escaping (Double) -> Void) {}
}

/// 追跡ループが待つ mouseUp をその場で返す窓。
///
/// `NSApp.postEvent` で積む形にはしない。テストのプロセスが**残りを実行しないまま終了コード 0 で
/// 終わる**(実測: `exit` の呼び出し元は `swift_task_asyncMainDrainQueue`。イベントの処理で
/// メインの run loop が止まるためと推定しているが、確かめていない)。
private final class MouseUpWindow: NSWindow {
    static let clickPoint = NSPoint(x: 30, y: 25)

    /// ボタンを離す位置。nil なら離さない(追跡ループの期限切れ = 長押し)。
    var releasePoint: NSPoint? = clickPoint

    func mouseEvent(
        _ type: NSEvent.EventType, at point: NSPoint = clickPoint, modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: modifiers, timestamp: 0,
            windowNumber: windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0
        )
    }

    override func nextEvent(
        matching _: NSEvent.EventTypeMask, until _: Date?, inMode _: RunLoop.Mode, dequeue _: Bool
    ) -> NSEvent? {
        releasePoint.flatMap { mouseEvent(.leftMouseUp, at: $0) }
    }
}

/// 履歴ボタンの押し方。
enum HistoryButtonPress: CaseIterable {
    case click, performClick, accessibilityPress
    case longPress, rightClick, commandClick, controlClick, releaseOutside

    /// 1 段移動する押し方。残りは履歴メニューを開くか、何もしない。
    static let primary: [Self] = [.click, .performClick, .accessibilityPress]
}

/// ショートカット表示の配線を測るテストが共有する窓と、ボタンの押し方。
///
/// メニューは `NSApp.mainMenu` を差し替えずに渡す(並行して走る他のテストと共有しないため)。
@MainActor
struct ShortcutHintFixture {
    let mainMenu = MainMenuFixture()
    let file = URL(fileURLWithPath: "/mock/a.md")

    /// 全ボタンが有効な窓: Markdown をソースの差分で表示し、履歴の途中にいる。
    func makeController(renderer: FindCountingRenderer = .init()) async -> ViewerWindowController {
        let next = URL(fileURLWithPath: "/mock/b.md")
        let last = URL(fileURLWithPath: "/mock/c.md")
        let controller = ViewerWindowControllerFixture(
            file: file, extraFiles: [next, last], contents: "# a",
            // リポジトリに居ることにする。管理外だと、解決が着地した時点で差分が選べなくなる。
            gitFileIndex: RecordingGitFileIndex(repositoryRoot: file.deletingLastPathComponent()),
            documentRenderer: renderer, mainMenu: { [mainMenu] in mainMenu.menu() }
        ).controller
        for url in [next, last] {
            controller.switchFile(to: url)
        }
        controller.navigateHistory(by: -1)
        controller.applyDisplayMode(.diff)
        await settleDiffTestController(controller)
        controller.refreshUIState()
        return controller
    }

    func toolbarItem(
        _ identifier: NSToolbarItem.Identifier, in controller: ViewerWindowController
    ) throws -> NSToolbarItem {
        try #require(controller.window?.toolbar?.items.first { $0.itemIdentifier == identifier })
    }

    /// 履歴メニューを開く押し方は、`entries` が空のボタンにだけ使う(空でないとメニューが開いて止まる)。
    func press(_ button: HistoryButtonView, by press: HistoryButtonPress) throws {
        let window = MouseUpWindow(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 60), styleMask: [], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        button.frame = NSRect(x: 10, y: 10, width: 40, height: 30)
        window.contentView?.addSubview(button)
        // 窓に載っていないとクリックが完結せず、長押し扱いで履歴メニューが開いて止まる。
        try #require(button.window === window)
        switch press {
        case .performClick: button.performClick(nil)
        // 戻り値は見ない。アクションが届いても false を返す(実測)。
        case .accessibilityPress: _ = button.accessibilityPerformPress()
        case .rightClick: try button.rightMouseDown(with: #require(window.mouseEvent(.rightMouseDown)))
        case .click, .longPress, .commandClick, .controlClick, .releaseOutside:
            if press == .longPress { window.releasePoint = nil }
            if press == .releaseOutside { window.releasePoint = NSPoint(x: 90, y: 55) }
            let modifiers: NSEvent.ModifierFlags = switch press {
            case .commandClick: .command
            case .controlClick: .control
            default: []
            }
            try button.mouseDown(with: #require(window.mouseEvent(.leftMouseDown, modifiers: modifiers)))
        }
    }

    /// ツールバーに載っていない、同じ配線の履歴ボタン。`press` は自前の窓へ載せるので、
    /// ツールバーが持っているビューを抜き取らずに済むよう、新しく作ったものを渡す。
    func detachedButton(
        _ identifier: NSToolbarItem.Identifier, in controller: ViewerWindowController
    ) throws -> HistoryButtonView {
        let toolbar = try #require(controller.window?.toolbar)
        let item = controller.toolbarController?.toolbar(
            toolbar, itemForItemIdentifier: identifier, willBeInsertedIntoToolbar: false
        )
        return try #require(item?.view as? HistoryButtonView)
    }
}
