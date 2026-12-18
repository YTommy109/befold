import Foundation

/// HTML を読み込んだ時点で分かる性質。本文と同じ結果(`ViewerLoadPipeline.Outcome.text`)で運び、
/// 同じ着地で表示状態に入れる。別々に届くと、前のファイルの性質が次の本文に付く。
public struct HTMLTraits: Sendable, Equatable {
    /// 文字コードの宣言(BOM か meta charset)があるか。
    public let hasDeclaredCharset: Bool
    /// ブラウザなら実行される script 要素を含むか。befold は実行しないので、案内を出す判定に使う。
    public let hasExecutableScript: Bool

    public init(hasDeclaredCharset: Bool, hasExecutableScript: Bool) {
        self.hasDeclaredCharset = hasDeclaredCharset
        self.hasExecutableScript = hasExecutableScript
    }
}
