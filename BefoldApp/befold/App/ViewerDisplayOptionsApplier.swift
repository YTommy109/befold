import AppKit
import BefoldKit

/// CLI 由来の表示オプションを、既に開いているウィンドウ 1 つへ適用する規則。
///
/// 上書きは `CLIDisplayOverrides` 1 つで表し、窓へは 1 回だけ当てる——新しい窓は
/// `ViewerWindowController.init`(生成の順序に制約があるため)、既存の窓はここ(TASK-945.3)。
/// **新しく作った窓へは呼ばない。** 呼ぶと同じ上書きが 2 回当たり、一覧を取り直す
/// (`FolderWindowCLIOptionsTests` が落とす)。名前を与えてあるのは、適用規則をウィンドウ生成なしに
/// 検証できるようにするため(素通りさせるとフラグが黙って捨てられる: TASK-413)。
///
/// どの値も窓のライブ値だけを変え、保存値は書かない(利用者が変えたわけではないため)。
/// そのウィンドウが既存か新規か、他にいくつ窓が開いているか、前面化するかは知らない
/// (前面化は呼び出し側の責務)。同一ファイルが複数ウィンドウで開いていても適用先を
/// 1 つに揃えるのは、表示モードが窓ごとのライブ値だから(ADR 0002)。
@MainActor
enum ViewerDisplayOptionsApplier {
    /// options を controller へ適用する。
    /// - Parameter forceSidebarVisible: フォルダーオープンによるサイドバー強制表示。
    ///   CLI の明示指定(`--sidebar`/`--no-sidebar`)があればそちらが優先される。
    static func apply(
        _ options: CLIOpenOptions, to controller: ViewerWindowController, forceSidebarVisible: Bool
    ) {
        let overrides = CLIDisplayOverrides(options)
        if let showLineNumbers = overrides.showLineNumbers {
            controller.store.lineNumbersSetting.applyOverride(showLineNumbers)
        }
        controller.applyCLIDisplay(overrides)
        // 並び順は「指定があったときだけ」触り、指定されれば取り直す。
        if let sortOrder = overrides.sortOrder {
            controller.fileListModel.display.applyCLIOverride(sortOrder: sortOrder)
            controller.sidebar.refreshFileList()
        }
        let display = controller.fileListModel.display
        if let hiddenFiles = overrides.showHiddenFiles, hiddenFiles != display.showHiddenFiles {
            display.applyCLIOverride(showHiddenFiles: hiddenFiles)
            controller.sidebar.refreshFileList()
        }
        // 開閉の解決順は新しい窓と同じ関数が持つ(CLI の明示指定 > フォルダーオープンの強制表示)。
        let collapsed = ViewerWindowOpenPolicy.requestedSidebarCollapsed(
            showSidebar: overrides.showSidebar, forceSidebarVisible: forceSidebarVisible
        )
        if let collapsed { controller.setSidebarCollapsed(collapsed) }
        // store の直接書き換え(行番号の上書き)はツールバーへ通知されないため、
        // 他経路の間接発火に頼らずここで明示的に再同期する。
        controller.refreshUIState()
    }
}
