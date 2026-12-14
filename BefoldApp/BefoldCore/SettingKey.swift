import Foundation

/// 設定の及ぶ範囲。`SettingKey` の型引数として使い、値は持たない。
///
/// 範囲を型に載せるのは、宣言で終わらせず型検査に効かせるため。窓ごとのライブ値の
/// 出発点を扱う汎用型(TASK-945.2)は `WindowDefault` のキーしか受け取らない。
public protocol SettingScope {}

public enum SettingScopes {
    /// アプリ全体で 1 つの値。変えるとすべての窓に効く。
    public enum AppWide: SettingScope {}
    /// 窓ごとのライブ値の出発点(ADR 0002 の保存値)。次に開く窓だけが読む。
    public enum WindowDefault: SettingScope {}
    /// ファイルごとの値。
    public enum PerPath: SettingScope {}
    /// 前回のセッションの復元に使う値。
    public enum Session: SettingScope {}
}

public typealias AppSetting<Value: Sendable> = SettingKey<Value, SettingScopes.AppWide>
public typealias WindowDefaultSetting<Value: Sendable> = SettingKey<Value, SettingScopes.WindowDefault>
public typealias PerPathSetting<Value: Sendable> = SettingKey<Value, SettingScopes.PerPath>
public typealias SessionSetting<Value: Sendable> = SettingKey<Value, SettingScopes.Session>

/// 設定 1 つの宣言: 保存先のキー名・既定値・範囲・保存形式との変換。
///
/// 宣言は `SettingKeys`(BefoldCore とアプリの 2 ファイル)にだけ置く。読み書きは
/// `KeyValueStorage` の拡張が行い、未設定(キーが無い)・型違い・読めない値は
/// すべて既定値として読む。
public struct SettingKey<Value: Sendable, Scope: SettingScope>: Sendable {
    public let name: String
    public let defaultValue: Value
    let decode: @Sendable (Any) -> Value?
    /// nil を返すとキーごと消す(省略可能な設定の nil)。
    let encode: @Sendable (Value) -> Any?

    public init(
        _ name: String,
        default defaultValue: Value,
        decode: @escaping @Sendable (Any) -> Value?,
        encode: @escaping @Sendable (Value) -> Any?
    ) {
        self.name = name
        self.defaultValue = defaultValue
        self.decode = decode
        self.encode = encode
    }
}

public extension SettingKey where Value == Bool {
    /// `as? Bool` で読む(NSNumber を含む)。`bool(forKey:)` と違い、未設定は既定値になる。
    static func bool(_ name: String, default defaultValue: Bool) -> Self {
        Self(name, default: defaultValue, decode: { $0 as? Bool }, encode: { $0 })
    }
}

public extension SettingKey where Value == Int {
    static func int(_ name: String, default defaultValue: Int) -> Self {
        Self(name, default: defaultValue, decode: { $0 as? Int }, encode: { $0 })
    }
}

public extension SettingKey where Value == String {
    static func string(_ name: String, default defaultValue: String) -> Self {
        Self(name, default: defaultValue, decode: { $0 as? String }, encode: { $0 })
    }
}

public extension SettingKey where Value == String? {
    /// 省略可能な文字列。nil を書くとキーを消す。
    static func optionalString(_ name: String) -> Self {
        Self(name, default: nil, decode: { $0 as? String }, encode: { $0 })
    }
}

public extension SettingKey where Value == Double? {
    /// 省略可能な数値。nil を書くとキーを消す。
    static func optionalDouble(_ name: String) -> Self {
        Self(name, default: nil, decode: { $0 as? Double }, encode: { $0 })
    }
}

public extension SettingKey where Value == [String] {
    /// 文字列の配列。未設定は既定値、空配列は空配列として読む。
    static func stringArray(_ name: String, default defaultValue: [String] = []) -> Self {
        Self(name, default: defaultValue, decode: { $0 as? [String] }, encode: { $0 })
    }
}

public extension SettingKey where Value: RawRepresentable, Value.RawValue == String {
    /// 文字列の rawValue で保存する列挙。知らない値(古い版・新しい版が書いた値)は既定値になる。
    static func rawRepresentable(_ name: String, default defaultValue: Value) -> Self {
        Self(
            name,
            default: defaultValue,
            decode: { ($0 as? String).flatMap(Value.init(rawValue:)) },
            encode: { $0.rawValue }
        )
    }
}

public extension SettingKey where Value: Codable {
    /// Codable を JSON の Data で保存する。読めない Data は `.undecodable` になる。
    static func json(_ name: String, default defaultValue: Value) -> Self {
        Self(
            name,
            default: defaultValue,
            decode: { raw in
                guard let data = raw as? Data else { return nil }
                return try? JSONDecoder().decode(Value.self, from: data)
            },
            encode: { try? JSONEncoder().encode($0) }
        )
    }
}

public extension SettingKey where Value == [String: Double] {
    /// パスをキーにした数値の辞書(ファイルごとの値)。要素の型が合わない辞書は読めない値として扱う。
    static func pathDictionary(_ name: String) -> Self {
        Self(name, default: [:], decode: { $0 as? [String: Double] }, encode: { $0 })
    }
}
