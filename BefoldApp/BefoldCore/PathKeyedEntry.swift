import Foundation

/// ファイルごとの値 1 件。配列の並びに意味を持たせるため、辞書ではなくこの形の配列で保存する。
public struct PathKeyedEntry<Value: Codable & Sendable>: Codable, Sendable {
    /// `URL.normalizedPathKey`。
    public let path: String
    public let value: Value

    public init(path: String, value: Value) {
        self.path = path
        self.value = value
    }
}
