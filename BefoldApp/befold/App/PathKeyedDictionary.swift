import BefoldKit
import Foundation

/// 設定の置き場にある「正規化パス → 値」を、件数の上限付きで読み書きする共通基盤。
/// キーの正規化(normalizedPathKey)と rename 時のキー付け替え、古い値の追い出しの規約をここに集約する。
///
/// 値は新しく書いた順の配列で保存し、上限を超えたら最後に書いたのが最も古いものから消える。
/// 読み取りでは並びを変えない(ファイルを開くたびに設定を書き直さないため)。
struct PathKeyedDictionary<Value: Codable & Sendable> {
    private let storage: any KeyValueStorage
    private let key: PerPathSetting<[PathKeyedEntry<Value>]>
    private let limit: Int

    /// - Parameter limit: 保存件数の上限。上限の無い表を作れないよう必須にしている。
    init(storage: any KeyValueStorage, key: PerPathSetting<[PathKeyedEntry<Value>]>, limit: Int) {
        self.storage = storage
        self.key = key
        self.limit = limit
    }

    /// 指定ファイルの保存値を返す。保存がなければ nil。
    func value(for url: URL) -> Value? {
        let path = url.normalizedPathKey
        return entries().first { $0.path == path }?.value
    }

    /// 指定ファイルの値を先頭(最も新しい)へ保存し、上限を超えた古い値を消す。
    func setValue(_ value: Value, for url: URL) {
        save(value, at: url.normalizedPathKey, removing: [])
    }

    /// ファイルの rename / move に伴い、旧パスの値を新パスへ引き継ぐ。
    /// 旧パスに保存値がなければ何もしない。移行後は旧キーを削除し、新パスを最も新しい値として扱う。
    func migrateValue(from oldURL: URL, to newURL: URL) {
        let oldKey = oldURL.normalizedPathKey
        let newKey = newURL.normalizedPathKey
        guard oldKey != newKey, let value = entries().first(where: { $0.path == oldKey })?.value else { return }
        save(value, at: newKey, removing: [oldKey])
    }

    private func save(_ value: Value, at path: String, removing others: Set<String>) {
        let removed = others.union([path])
        let rest = entries().filter { !removed.contains($0.path) }
        let updated = [PathKeyedEntry(path: path, value: value)] + rest
        storage.set(Array(updated.prefix(limit)), for: key)
    }

    private func entries() -> [PathKeyedEntry<Value>] {
        storage.value(key)
    }
}
