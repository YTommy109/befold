import BefoldKit
import Foundation

/// サイドバー表示 4 値の**アプリ全体の既定値**を永続化する。
///
/// 保持する値の意味は「次に開くウィンドウの出発点」であって、開いている窓の現在値ではない
/// (ADR 0002「窓の状態」)。ライブ値は窓ごとの `FileListModel` にあり、窓はこの型を
/// 参照しない——窓が受け取るのは `binding()` の出発点と、読み取りを持たない記録口だけ。
///
/// 4 キーをそれぞれ `WindowDefault` で持ち、4 値の組として束ねる(TASK-945.2)。1 つの
/// `WindowDefault` に変換関数で詰めないのは、キーごとの範囲検査(`WindowDefaultSetting`)を
/// 通すため。キー名と値の形は変えていないので、既存ユーザーの保存値はそのまま引き継がれる。
@MainActor
final class SidebarDisplayDefaults: WindowDefaultRecording {
    private let showHiddenFiles: WindowDefault<Bool>
    private let showChangedFilesOnly: WindowDefault<Bool>
    private let layoutMode: WindowDefault<SidebarLayoutMode>
    private let sortOrder: WindowDefault<SortOrder>

    init(storage: any KeyValueStorage) {
        showHiddenFiles = WindowDefault(storage: storage, key: SettingKeys.showHiddenFiles)
        showChangedFilesOnly = WindowDefault(storage: storage, key: SettingKeys.showChangedFilesOnly)
        layoutMode = WindowDefault(storage: storage, key: SettingKeys.sidebarLayoutMode)
        sortOrder = WindowDefault(storage: storage, key: SettingKeys.sidebarSortOrder)
    }

    /// 次に開く窓の出発点。**読むのは窓の外だけ**(窓の生成時と、窓が無いときの Quick Open)。
    var settings: SidebarDisplaySettings {
        SidebarDisplaySettings(
            showHiddenFiles: showHiddenFiles.savedValue,
            showChangedFilesOnly: showChangedFilesOnly.savedValue,
            layoutMode: layoutMode.savedValue,
            sortOrder: sortOrder.savedValue
        )
    }

    /// 窓に渡す出発点と記録口。窓を作るたびに呼ぶ。
    func binding() -> WindowDefaultBinding<SidebarDisplaySettings> {
        WindowDefaultBinding(initialValue: settings, recording: self)
    }

    /// 4 値の最新値を記録する。変わっていないキーは書かない(各 `WindowDefault` が同値を落とす)。
    func record(_ settings: SidebarDisplaySettings) {
        showHiddenFiles.record(settings.showHiddenFiles)
        showChangedFilesOnly.record(settings.showChangedFilesOnly)
        layoutMode.record(settings.layoutMode)
        sortOrder.record(settings.sortOrder)
    }
}
