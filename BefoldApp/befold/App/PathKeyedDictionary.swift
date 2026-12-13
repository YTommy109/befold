import BefoldKit
import Foundation

/// 設定の置き場にある「正規化パス → 値」辞書を読み書きする共通基盤。
/// キーの正規化(normalizedPathKey)と rename 時のキー付け替えの規約をここに集約する。
struct PathKeyedDictionary<Value: Sendable> {
    private let storage: any KeyValueStorage
    private let key: PerPathSetting<[String: Value]>

    init(storage: any KeyValueStorage, key: PerPathSetting<[String: Value]>) {
        self.storage = storage
        self.key = key
    }

    /// 指定ファイルの保存値を返す。保存がなければ nil。
    func value(for url: URL) -> Value? {
        values()[url.normalizedPathKey]
    }

    /// 指定ファイルの値を保存する。
    func setValue(_ value: Value, for url: URL) {
        var dict = values()
        dict[url.normalizedPathKey] = value
        storage.set(dict, for: key)
    }

    /// ファイルの rename / move に伴い、旧パスの値を新パスへ引き継ぐ。
    /// 旧パスに保存値がなければ何もしない。移行後は旧キーを削除する。
    func migrateValue(from oldURL: URL, to newURL: URL) {
        let oldKey = oldURL.normalizedPathKey
        let newKey = newURL.normalizedPathKey
        guard oldKey != newKey else { return }
        var dict = values()
        guard let value = dict.removeValue(forKey: oldKey) else { return }
        dict[newKey] = value
        storage.set(dict, for: key)
    }

    private func values() -> [String: Value] {
        storage.value(key)
    }
}
