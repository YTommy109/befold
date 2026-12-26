import BefoldKit

/// CLI が指定した「この起動限りの」表示の上書き。`CLIOpenOptions` から開く要求ごとに 1 回だけ作り、
/// 窓へ 1 回だけ当てる——新しい窓は `ViewerWindowController.init`、既存の窓は
/// `ViewerDisplayOptionsApplier`(TASK-945.3)。
///
/// どの値も窓のライブ値だけを変え、保存値(次に開く窓の出発点)へは書かない。利用者が変えたわけでは
/// ないため。値ごとに引数で運ぶと、増えるたびに両方の経路の引数列を直すことになる。
struct CLIDisplayOverrides: Equatable {
    var mode: ViewerDisplayMode?
    var comparisonTarget: GitComparisonTarget?
    /// 開いた直後に表示する行(1 始まり)。
    var line: Int?
    var sortOrder: SortOrder?
    var showHiddenFiles: Bool?
    var showChangedFilesOnly: Bool?
    var showLineNumbers: Bool?
    /// `--sidebar` / `--no-sidebar`。
    var showSidebar: Bool?

    static let none = CLIDisplayOverrides()

    /// サイドバー表示 4 値への上書き。新しい窓も既存の窓もこの値を当てる。
    var sidebar: SidebarDisplayOverrides {
        SidebarDisplayOverrides(
            sortOrder: sortOrder, showHiddenFiles: showHiddenFiles, showChangedFilesOnly: showChangedFilesOnly
        )
    }

    /// 窓の生成時に、最初の一覧を取る前にストアへ入れておく値(行番号と比較基準)。
    ///
    /// 比較基準を後から当てると、最初に取った git の状態が基準違いで捨てられ、`--changed-only` の
    /// 一覧に絞り込む前の全件が見える(TASK-968)。
    @MainActor
    func seed(_ store: ViewerStore) {
        if let showLineNumbers { store.lineNumbersSetting.applyOverride(showLineNumbers) }
        if let comparisonTarget { store.comparisonTarget = comparisonTarget }
    }
}

extension CLIDisplayOverrides {
    init(_ options: CLIOpenOptions) {
        self.init(
            mode: options.viewerDisplayMode, comparisonTarget: options.viewerComparisonTarget,
            line: options.line, sortOrder: options.sortOrder != nil ? options.viewerSortOrder : nil,
            showHiddenFiles: options.showHiddenFiles, showChangedFilesOnly: options.showChangedFilesOnly,
            showLineNumbers: options.showLineNumbers, showSidebar: options.showSidebar
        )
    }
}
