import Foundation

/// サイドバーのファイル名フィルターで使う、`*`/`?` のみをサポートするワイルドカード照合。
/// `[...]` などその他の glob 構文や正規表現は特殊解釈せず、リテラル文字として扱う。
public struct WildcardMatcher {
    private let regex: NSRegularExpression?

    /// 一覧の全行で同じ正規表現を使う。空入力では絞り込まない。
    public init(pattern: String) {
        // 通常の検索語は部分一致を直接探す。ワイルドカードや結合文字などは
        // 前後の * と連結したときの文字境界も含め、従来の正規表現で扱う。
        // 結合文字(U+093E など)は isLetter が真になるので、結合記号を含む文字は
        // 速い経路へ入れない(TASK-959)。
        let literal = !pattern.isEmpty && pattern.allSatisfy(Self.isPlainLiteral)
        let expression = literal
            ? NSRegularExpression.escapedPattern(for: pattern)
            : "^\(Self.regexPattern(wrapping: pattern))$"
        regex = try? NSRegularExpression(
            pattern: expression,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        )
    }

    public func matches(_ name: String) -> Bool {
        guard let regex else { return false }
        return regex.rangeOfFirstMatch(in: name, range: NSRange(name.startIndex..., in: name)).location != NSNotFound
    }

    /// `pattern` を `name` に対して大文字小文字を無視した部分一致で評価する。
    /// 前後の文字列は任意なので、
    /// 呼び出し側で前後にワイルドカードを補う必要はない。
    public static func matches(pattern: String, in name: String) -> Bool {
        pattern.isEmpty || WildcardMatcher(pattern: pattern).matches(name)
    }

    private static func isPlainLiteral(_ character: Character) -> Bool {
        guard !character.unicodeScalars.contains(where: isCombiningMark) else { return false }
        return character.isLetter || character.isNumber || " ._-".contains(character)
    }

    private static func isCombiningMark(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: true
        default: false
        }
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
