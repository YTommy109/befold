import Foundation

/// 状態でラベルが入れ替わるビューアコマンドの文言。
///
/// 同じトグルの文言をメニュー(validateMenuItem)とツールバー(ツールチップ・
/// アクセシビリティ説明)の双方が出すため、対になる 2 つの文言をここに集約する。
/// 片方だけ差し替えるとメニューとツールバーで表記が食い違う。
enum ViewerCommandTitles {
    /// View > 行番号表示。表示中なら「隠す」、非表示なら「表示する」。
    static func lineNumbers(isShown: Bool) -> String {
        isShown
            ? String(localized: "menu.view.hideLineNumbers", bundle: .l10n)
            : String(localized: "menu.view.showLineNumbers", bundle: .l10n)
    }

    /// Bookmarks メニューのトグル。登録済みなら「解除」、未登録なら「追加」。
    static func bookmark(isBookmarked: Bool) -> String {
        isBookmarked
            ? String(localized: "menu.bookmarks.remove", bundle: .l10n)
            : String(localized: "menu.bookmarks.add", bundle: .l10n)
    }

    /// View > 変更の表示(⌘3)とツールバーの差分ボタン。表示中なら「隠す」、それ以外なら「表示」。
    static func diff(isShown: Bool) -> String {
        isShown
            ? String(localized: "menu.view.hideDiff", bundle: .l10n)
            : String(localized: "menu.view.showDiff", bundle: .l10n)
    }

    /// ツールバーの差分レイアウトのボタン。オン・オフで変わらない。
    static var diffLayout: String {
        String(localized: "menu.view.diffSideBySide", bundle: .l10n)
    }

    /// ツールバーの戻る / 進む。
    static func history(isBack: Bool) -> String {
        String(localized: isBack ? "toolbar.back" : "toolbar.forward", bundle: .l10n)
    }

    /// View > ソース表示。ソース表示中なら「レンダリング表示へ」、それ以外なら「ソース表示へ」。
    static func sourceView(isSourceMode: Bool) -> String {
        isSourceMode
            ? String(localized: "menu.view.showRendered", bundle: .l10n)
            : String(localized: "menu.view.toggleSource", bundle: .l10n)
    }
}
