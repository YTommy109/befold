import Foundation

/// 設定を保存するキー値の置き場。ストアは UserDefaults ではなくこれに依存する(TASK-945.1)。
///
/// 要求は生の 3 操作だけにしてある。`bool(forKey:)` のような便利メソッドを持たせないのは、
/// 「未設定」と「false」を区別しない読み方をストアから書けなくするため。読み書きは
/// `SettingKey` を受ける拡張(`value(_:)` / `set(_:for:)` ほか)を通す。
///
/// 本番は `UserDefaults` がそのまま準拠する。テストは `InMemoryKeyValueStorage` を渡す。
public protocol KeyValueStorage: AnyObject, Sendable {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
}

extension UserDefaults: KeyValueStorage {}

/// 保存値を読んだ結果。壊れた値を既定値と区別したい呼び手だけが使う
/// (壊れた値を上書きせずに残す `RecentRepositoriesStore` など)。
public enum SettingLoad<Value> {
    /// キーが無い。
    case absent
    case decoded(Value)
    /// キーはあるが、宣言した型として読めない。
    case undecodable
}

public extension KeyValueStorage {
    /// 保存値。未設定・型違い・読めない値は、どれも宣言した既定値になる。
    func value<Value>(_ key: SettingKey<Value, some Any>) -> Value {
        guard case let .decoded(value) = load(key) else { return key.defaultValue }
        return value
    }

    /// 未設定と既定値を区別する必要がある呼び手だけが使う。
    func hasValue(_ key: SettingKey<some Any, some Any>) -> Bool {
        object(forKey: key.name) != nil
    }

    func load<Value>(_ key: SettingKey<Value, some Any>) -> SettingLoad<Value> {
        guard let raw = object(forKey: key.name) else { return .absent }
        guard let value = key.decode(raw) else { return .undecodable }
        return .decoded(value)
    }

    /// 値を書く。`encode` が nil を返す値(省略可能な設定の nil)はキーごと消す。
    func set<Value>(_ value: Value, for key: SettingKey<Value, some Any>) {
        if let encoded = key.encode(value) {
            set(encoded, forKey: key.name)
        } else {
            removeObject(forKey: key.name)
        }
    }

    func remove(_ key: SettingKey<some Any, some Any>) {
        removeObject(forKey: key.name)
    }
}
