import Foundation

/// サイドバーの表示設定 4 値の**この窓でのライブ値**(ADR 0002「窓の状態」)。
///
/// `FileListModel` から分けているのは、この 4 値がモデル自身からほとんど読まれない
/// から。実測(TASK-604.6 着手時)では `sortOrder` / `showHiddenFiles` / `layoutMode` は
/// `FileListModel` 内から一度も読まれておらず、読み手は全部外側だった。
/// `SidebarTransientState`(保存値の対を持たない一時的な見せ方)と並ぶ兄弟型。
///
/// **この窓での真実の源はここ。** アプリ全体の保存値(`SidebarDisplayDefaults`)は
/// 窓の生成時に読む初期値にすぎず、生きている窓は読み直さない(読み直すと他窓の操作が
/// 後から効く)。
///
/// **書き込み口は下の 2 メソッドだけ**で、各値は `private(set)`。かつては
/// 「変更の入口は `SidebarListingCoordinator.applyDisplayChange` の 1 本だけ」を doc
/// コメントで宣言していたが、それは守られず `ViewerDisplayOptionsApplier` が
/// 直接代入していた。入口の区別を型に持たせて、doc ではなく構造で分ける。
@MainActor
@Observable
final class SidebarDisplayState {
    /// 4 値のスナップショット。既定値への書き戻しとメニュー項目の状態導出は
    /// これをそのまま読む(同じ 1 箇所を読むための窓)。
    var settings: SidebarDisplaySettings {
        SidebarDisplaySettings(
            showHiddenFiles: showHiddenFiles, showChangedFilesOnly: showChangedFilesOnly,
            layoutMode: layoutMode, sortOrder: sortOrder
        )
    }

    // 値ごとに観測を分ける。一覧の絞り込みは showChangedFilesOnly だけを読むので、ほかの値を
    // 変えただけでは一覧を再評価しない。並び順の変更で一覧が更新されるのは、並べ替えた行
    // (SidebarTreePresenter.reorderRows)や新しい列挙結果が反映されたとき。
    private(set) var showHiddenFiles: Bool
    private(set) var showChangedFilesOnly: Bool
    private(set) var layoutMode: SidebarLayoutMode
    private(set) var sortOrder: SortOrder

    init(settings: SidebarDisplaySettings) {
        showHiddenFiles = settings.showHiddenFiles
        showChangedFilesOnly = settings.showChangedFilesOnly
        layoutMode = settings.layoutMode
        sortOrder = settings.sortOrder
    }

    /// 利用者の操作による変更。**呼んでよいのは
    /// `SidebarListingCoordinator.applyDisplayChange` だけ**——向こうが
    /// 「ライブ値の更新・既定値の書き戻し・値ごとの後処理」を対で走らせる。
    /// ここは値を変えるだけで、書き戻しも後処理も持たない。
    func apply(_ change: SidebarDisplayChange) {
        let next = settings.applying(change)
        switch change {
        case .toggleHiddenFiles: showHiddenFiles = next.showHiddenFiles
        case .toggleChangedFilesOnly: showChangedFilesOnly = next.showChangedFilesOnly
        case .toggleLayoutMode: layoutMode = next.layoutMode
        case .setSortOrder: sortOrder = next.sortOrder
        }
    }

    /// CLI の `--sort` / `--hidden-files` / `--changed-only` によるこの起動限りの上書き
    /// (`ViewerDisplayOptionsApplier`)。**既定値を書き換えない**のが `apply` との違いで、
    /// 利用者が設定を変えたわけではないため次に開く窓へ持ち越さない。
    /// メソッドを分けてあるのがその区別の担保(以前は同じ直接代入で見分けが付かなかった)。
    ///
    /// 値の混ぜ方は窓の生成時と同じ `SidebarDisplayOverrides.applied(to:)` に任せる。変わらない値へは
    /// 代入しない。同値の代入で読み手が再評価されるかは、ツールチェーンの版で変わりうるため。
    /// 表示形式だけは、CLI から指定できるようにするならここでは足りない。切り替えの前後処理を
    /// `SidebarLayoutTransition` が持つため。
    func applyCLIOverride(_ overrides: SidebarDisplayOverrides) {
        let next = overrides.applied(to: settings)
        if next.showHiddenFiles != showHiddenFiles { showHiddenFiles = next.showHiddenFiles }
        if next.showChangedFilesOnly != showChangedFilesOnly { showChangedFilesOnly = next.showChangedFilesOnly }
        if next.layoutMode != layoutMode { layoutMode = next.layoutMode }
        if next.sortOrder != sortOrder { sortOrder = next.sortOrder }
    }
}
