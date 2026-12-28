import AppKit
import Observation

/// 押したボタンと同じ操作のショートカットを、画面下部に短く出す表示の状態(TASK-970)。窓ごとに 1 個。
///
/// **イベントの種類は見ない。** キーとメニューの操作は窓や AppDelegate のアクションへ直接届き、
/// ここを通らない。`buttonClicked` を呼んでよいのはボタンの入口だけで、メニューと共用の
/// メソッドから呼ぶと、キーで操作した人にも表示が出る。
@MainActor
@Observable
final class ShortcutHintModel {
    /// いま出している文言。出していなければ nil。
    private(set) var text: String?
    /// 自動で消すタスク。完了を待てる観測点はここだけ。
    @ObservationIgnored private(set) var dismissTask: Task<Void, Never>?

    private let preference: ShortcutHintPreference
    private let isAllowed: Bool
    private let mainMenu: () -> NSMenu?
    private let displayDuration: Duration

    /// - Parameters:
    ///   - isAllowed: この窓で出してよいか(`ViewerWindowKind.showsShortcutHint`)。
    ///   - mainMenu: キーを引くメニュー。押されたときに読む。
    init(
        preference: ShortcutHintPreference,
        isAllowed: Bool,
        mainMenu: @escaping () -> NSMenu?,
        displayDuration: Duration = .seconds(2)
    ) {
        self.preference = preference
        self.isAllowed = isAllowed
        self.mainMenu = mainMenu
        self.displayDuration = displayDuration
    }

    /// 窓に持たせる 1 個を作る。
    convenience init(shared: ViewerWindowDependencies, kind: ViewerWindowKind) {
        self.init(
            preference: shared.shortcutHintPreference, isAllowed: kind.showsShortcutHint, mainMenu: shared.mainMenu
        )
    }

    /// ボタンが押された。前の表示は積み重ねず置き換える。
    /// - Parameter title: 機能名。操作で入れ替わるものは**押す前**の文言を渡す(ツールチップと揃う)。
    func buttonClicked(_ command: ButtonCommand, title: String) {
        let menu = mainMenu()
        guard isAllowed, preference.isEnabled, command.shortcut(in: menu) != nil else { return }
        dismissTask?.cancel()
        text = command.tooltip(title, in: menu)
        dismissTask = Task { [weak self, displayDuration] in
            try? await Task.sleep(for: displayDuration)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    /// 表示を消す。時間が来たときに自分で呼ぶほか、テストが表示を片付けるのに使う。
    func dismiss() {
        dismissTask?.cancel()
        text = nil
    }
}
