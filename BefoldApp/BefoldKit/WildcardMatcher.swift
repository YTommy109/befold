import Foundation

/// サイドバーのファイル名フィルターで使う、`*`/`?` のみをサポートするワイルドカード照合。
/// `[...]` などその他の glob 構文や正規表現は特殊解釈せず、リテラル文字として扱う。
public struct WildcardMatcher {
    private let regex: NSRegularExpression?

    /// 一覧の全行で同じ正規表現を使う。空入力では絞り込まない。
    public init(pattern: String) {
        regex = try? NSRegularExpression(
            pattern: "^\(Self.regexPattern(wrapping: pattern))$",
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        )
    }

    public func matches(_ name: String) -> Bool {
        guard let regex else { return false }
        return regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
    }

    /// `pattern` を `name` に対して大文字小文字を無視した部分一致で評価する。
    /// 内部的に `pattern` を `*<pattern>*` へラップしてから照合するため、
    /// 呼び出し側で前後にワイルドカードを補う必要はない。
    public static func matches(pattern: String, in name: String) -> Bool {
        pattern.isEmpty || WildcardMatcher(pattern: pattern).matches(name)
    }

    /// `pattern` を `*<pattern>*` にラップしたうえで、`*`→`.*`、`?`→`.` に変換し、
    /// それ以外の正規表現メタ文字はすべてエスケープした正規表現文字列を返す。
    private static func regexPattern(wrapping pattern: String) -> String {
        "*\(pattern)*".map { character -> String in
            switch character {
            case "*": ".*"
            case "?": "."
            default: NSRegularExpression.escapedPattern(for: String(character))
            }
        }.joined()
    }
}
