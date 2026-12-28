import BefoldKit

/// ボタンを押したときにショートカットを表示するか(アプリ全体の設定 / TASK-970)。
///
/// **値を溜めない。** 読むたびに置き場から取るので、設定を変えれば開いている窓の次の
/// クリックから効き、窓へ配り直す経路が要らない。
@MainActor
struct ShortcutHintPreference {
    private let storage: any KeyValueStorage

    init(storage: any KeyValueStorage) {
        self.storage = storage
    }

    var isEnabled: Bool {
        get { storage.value(SettingKeys.showsClickShortcutHint) }
        nonmutating set { storage.set(newValue, for: SettingKeys.showsClickShortcutHint) }
    }
}
