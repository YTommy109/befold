import AppKit

/// ViewerToolbarController がツールバー構築・アクション委譲のために参照する先。
/// ViewerWindowController が実装する。循環参照を避けるため ViewerToolbarController からは weak 参照する。
@MainActor
protocol ViewerToolbarHost: AnyObject {
    /// サイドバーのファイル一覧と選択状態。
    var fileListModel: FileListModel { get }
    /// 戻る/進むアイテムの有効状態と履歴メニューの中身。写しを経由せずここを読む(TASK-458)。
    var navigationHistory: NavigationHistory { get }
    /// 表示状態(ファイル種別・ソース表示可否・行番号表示)。
    var store: ViewerStore { get }
    /// いま何ができるか。ツールバーの有効/無効はここだけを見る(ADR 0002)。
    var capabilities: ViewerCapabilities { get }
    /// いまの表示モード。セグメントの選択位置と差分ボタンのオンオフに使う。
    var effectiveDisplayMode: ViewerDisplayMode { get }
    /// モード切替セグメントの選択変更を反映する。差分の有無は保つ。
    func selectSide(toSource: Bool)
    /// そのモードをいま選べるか(セグメント・差分ボタンの有効/無効に使う)。
    func canSelect(_ mode: ViewerDisplayMode) -> Bool
    /// 差分ボタン・メニュー表現から呼ばれる差分のオン・オフ。
    func toggleDiff(_ sender: Any?)
    /// 差分レイアウトボタン・メニュー表現から呼ばれる上下 / 左右の切替。
    func toggleDiffLayout(_ sender: Any?)
    /// 差分レイアウトが左右分割か。差分レイアウトボタンのオンオフ表示に使う。
    var isDiffLayoutSideBySide: Bool { get }
    /// 戻る/進むアイテム・メニュー表現から呼ばれる履歴ナビゲーション。
    func navigateHistory(by offset: Int)
    /// 行番号ボタン・メニュー表現から呼ばれる行番号表示トグル。
    func toggleLineNumbers(_ sender: Any?)
    /// 押したボタンのショートカット表示。
    var shortcutHint: ShortcutHintModel { get }
    /// 現在ファイルがブックマーク済みかどうか。ブックマークボタンのアイコン・色に使う。
    var isBookmarked: Bool { get }
    /// ブックマークボタン・メニュー表現から呼ばれるブックマークトグル。
    func toggleBookmark(_ sender: Any?)
}

extension ViewerToolbarHost {
    /// ツールバーのボタンが押されたときのショートカット表示(TASK-970)。
    ///
    /// 機能名は操作で入れ替わるので、**操作を実行する前に呼ぶ**。» メニューの項目も同じアクションを
    /// 使うため、メニューから来たものには出さない。
    func showShortcutHint(_ command: ButtonCommand, from sender: Any?) {
        guard !(sender is NSMenuItem), let title = toolbarTitle(of: command) else { return }
        shortcutHint.buttonClicked(command, title: title)
    }

    /// ツールバーのボタンの、いまの状態での機能名。ツールバーに無いボタンは nil。
    /// ツールチップと、押したときの表示の両方がここから引く。
    func toolbarTitle(of command: ButtonCommand) -> String? {
        switch command {
        case .back, .forward: ViewerCommandTitles.history(isBack: command == .back)
        case .rendered, .source:
            String(localized: ModeSegments.labelKey(for: command == .source ? .source : .rendered), bundle: .l10n)
        case .lineNumbers: ViewerCommandTitles.lineNumbers(isShown: store.showLineNumbers)
        case .diff: ViewerCommandTitles.diff(isShown: effectiveDisplayMode.showsDiff)
        case .diffLayout: ViewerCommandTitles.diffLayout
        case .bookmark: ViewerCommandTitles.bookmark(isBookmarked: isBookmarked)
        case .sidebarTreeLayout, .changedFilesOnly, .findNext, .findPrevious: nil
        }
    }
}
