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
///
/// 窓へ渡す記録口もキーごと(`SidebarDisplayRecorder`)。4 値の組で記録すると、CLI で上書きした
/// 値まで利用者が変えていないのに保存される(TASK-945.3 の実測)。
@MainActor
final class SidebarDisplayDefaults {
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

    /// 窓に渡す出発点と記録口(キーごと)。窓を作るたびに呼ぶ。
    func binding() -> SidebarDisplayBinding {
        SidebarDisplayBinding(
            initialValue: settings,
            recorder: SidebarDisplayRecorder(
                showHiddenFiles: showHiddenFiles, showChangedFilesOnly: showChangedFilesOnly,
                layoutMode: layoutMode, sortOrder: sortOrder
            )
        )
    }
}

/// サイドバー表示 4 値の、窓へ渡す出発点と記録口。
@MainActor
struct SidebarDisplayBinding {
    /// この窓の出発点。生成時に読んだ値で、後の記録では変わらない。
    let initialValue: SidebarDisplaySettings
    /// 窓の内側(一覧の取得と反映)へ渡すのはこちらだけ。読み取りを持たない。
    let recorder: SidebarDisplayRecorder
}

/// サイドバー表示 4 値の記録口。**読み取りを持たない**ので、窓が保存値を読み直す経路は
/// コンパイル時に作れない(ADR 0002「窓の状態の規則」2)。
@MainActor
struct SidebarDisplayRecorder {
    let showHiddenFiles: any WindowDefaultRecording<Bool>
    let showChangedFilesOnly: any WindowDefaultRecording<Bool>
    let layoutMode: any WindowDefaultRecording<SidebarLayoutMode>
    let sortOrder: any WindowDefaultRecording<SortOrder>

    /// 利用者の変更 1 つを、そのキーの記録口だけへ書く。ほかのキーのライブ値は CLI の上書きを
    /// 含みうるので書かない(TASK-945.3)。
    func record(_ change: SidebarDisplayChange, in settings: SidebarDisplaySettings) {
        switch change {
        case .toggleHiddenFiles: showHiddenFiles.record(settings.showHiddenFiles)
        case .toggleChangedFilesOnly: showChangedFilesOnly.record(settings.showChangedFilesOnly)
        case .toggleLayoutMode: layoutMode.record(settings.layoutMode)
        case .setSortOrder: sortOrder.record(settings.sortOrder)
        }
    }
}
