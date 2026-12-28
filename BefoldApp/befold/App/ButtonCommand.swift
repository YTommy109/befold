import AppKit

/// メニュー項目と同じ操作をするボタン。ツールチップに添えるショートカットを引くために使う(TASK-969)。
///
/// **キーの表記をここに書かない。** メインメニューの項目をアクションと tag で引き、その
/// キー等価から作る。項目名で引かないのは、表示/非表示のように状態で入れ替わるため。
/// 対応する項目が無くなると `ButtonCommandTests` が落ちる。
@MainActor
enum ButtonCommand: CaseIterable {
    case back, forward
    case lineNumbers, rendered, source, diff, diffLayout, bookmark
    case sidebarTreeLayout, changedFilesOnly
    case findNext, findPrevious

    private var action: Selector {
        switch self {
        case .back: #selector(ViewerWindowController.goBack(_:))
        case .forward: #selector(ViewerWindowController.goForward(_:))
        case .lineNumbers: #selector(ViewerWindowController.toggleLineNumbers(_:))
        case .rendered, .source: #selector(ViewerWindowController.selectDisplayMode(_:))
        case .diff: #selector(ViewerWindowController.toggleDiff(_:))
        case .diffLayout: #selector(ViewerWindowController.toggleDiffLayout(_:))
        case .bookmark: #selector(ViewerWindowController.toggleBookmark(_:))
        case .sidebarTreeLayout: #selector(AppDelegate.toggleSidebarTreeLayout(_:))
        case .changedFilesOnly: #selector(AppDelegate.toggleChangedFilesOnly(_:))
        case .findNext: #selector(ViewerWindowController.findNext(_:))
        case .findPrevious: #selector(ViewerWindowController.findPrevious(_:))
        }
    }

    /// 同じアクションを共有する項目を見分ける tag。共有しないものは既定の 0。
    private var tag: Int {
        switch self {
        case .rendered: ModeSegments.menuItemTag(for: .rendered)
        case .source: ModeSegments.menuItemTag(for: .source)
        default: 0
        }
    }

    /// メニューに割り当てたショートカットの表記(例: ⌘L)。項目かキーが無ければ nil。
    func shortcut(in mainMenu: NSMenu?) -> String? {
        let item = mainMenu?.items.lazy
            .compactMap(\.submenu)
            .flatMap(\.items)
            .first { $0.action == action && $0.tag == tag }
        guard let item, !item.keyEquivalent.isEmpty else { return nil }
        return MenuShortcutCatalog.keyDisplay(of: item)
    }

    /// 機能名にショートカットを添えたツールチップ(例: 行番号を表示 (⌘L))。
    /// アクセシビリティのラベルやメニューの項目名には使わず、機能名をそのまま渡すこと。
    func tooltip(_ title: String, in mainMenu: NSMenu? = NSApplication.shared.mainMenu) -> String {
        shortcut(in: mainMenu).map { "\(title) (\($0))" } ?? title
    }
}
