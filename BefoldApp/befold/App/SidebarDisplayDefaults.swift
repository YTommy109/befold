import BefoldKit
import Foundation

/// サイドバー表示 4 値の**アプリ全体の既定値**を永続化する。
///
/// 保持する値の意味は「次に開くウィンドウの出発点」であって、開いている窓の現在値ではない
/// (ADR 0002「窓の状態」)。ライブ値は窓ごとの `FileListModel` にあり、窓はこの型を
/// 参照しない——窓が受け取るのは初期値の `SidebarDisplaySettings`(値型)と、
/// 書き戻し用の `SidebarDisplayDefaultsRecording`(読み取りを持たないプロトコル)だけ。
///
/// TASK-480 以前は全ウィンドウで同一インスタンスを共有する「アプリ全体の現在値」だった。
/// キー名と値の形は変えていないため、既存ユーザーの保存値はそのまま初期値として引き継がれる。
@MainActor
final class SidebarDisplayDefaults: SidebarDisplayDefaultsProviding {
    private let storage: any KeyValueStorage

    /// 新しく開くウィンドウの初期値。**読むのは窓の生成時の 1 回だけ。**
    private(set) var settings: SidebarDisplaySettings

    /// 保存値はいずれもそのまま読む(表示の可否で降格しない)。
    init(storage: any KeyValueStorage) {
        self.storage = storage
        settings = SidebarDisplaySettings(
            showHiddenFiles: storage.value(SettingKeys.showHiddenFiles),
            showChangedFilesOnly: storage.value(SettingKeys.showChangedFilesOnly),
            layoutMode: storage.value(SettingKeys.sidebarLayoutMode),
            sortOrder: storage.value(SettingKeys.sidebarSortOrder)
        )
    }

    /// 4 値の最新値を既定値として記録する。窓が値を変えるたびに呼ばれ、後勝ちでよい。
    func record(_ settings: SidebarDisplaySettings) {
        guard settings != self.settings else { return }
        self.settings = settings
        storage.set(settings.showHiddenFiles, for: SettingKeys.showHiddenFiles)
        storage.set(settings.showChangedFilesOnly, for: SettingKeys.showChangedFilesOnly)
        storage.set(settings.layoutMode, for: SettingKeys.sidebarLayoutMode)
        storage.set(settings.sortOrder, for: SettingKeys.sidebarSortOrder)
    }
}
