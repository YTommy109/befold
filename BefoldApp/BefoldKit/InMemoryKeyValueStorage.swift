import Foundation

/// 辞書に持つだけの設定の置き場。テストが `UserDefaults.standard` を汚さずにストアを作るために使う。
///
/// BefoldTestSupport ではなくここに置くのは、あちらが BefoldKit に依存しない決まり
/// (Package.swift の同ターゲットのコメント)だから。TASK-945.1 以前はテスト側で
/// UserDefaults のサブクラスを作り、型付きセッターを個別に塞いでいた。ストアが
/// `KeyValueStorage` にしか依存しなくなったので、塞ぐべき口が無い。
///
/// 並列に走るテストから触られうるので、ロックで守る。
public final class InMemoryKeyValueStorage: KeyValueStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    public init() {}

    public func object(forKey key: String) -> Any? {
        lock.withLock { values[key] }
    }

    public func set(_ value: Any?, forKey key: String) {
        lock.withLock { values[key] = value }
    }

    public func removeObject(forKey key: String) {
        lock.withLock { _ = values.removeValue(forKey: key) }
    }

    /// 書かれた値の一覧。「このテストが書いたキー」を比べるテストが使う(UserDefaults と同名)。
    public func dictionaryRepresentation() -> [String: Any] {
        lock.withLock { values }
    }
}
