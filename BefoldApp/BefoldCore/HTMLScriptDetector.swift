import Foundation

/// HTML がブラウザなら実行される script 要素を含むかを判定する。
///
/// 見るのは script 要素だけで、`onclick` などの属性や `javascript:` のリンクは数えない。
/// `type` が無い・空・JavaScript の MIME・`module` のものを実行されるとみなす。それ以外
/// (JSON-LD・importmap・テンプレートなど)はデータで、動かなくても表示は欠けない。
public enum HTMLScriptDetector {
    // ponytail: HTML の完全な構文解析はしない。template の中と nomodule の script も数え、
    // `--!>` で閉じたコメントの後ろは見落とす。報告が来たら、その形をここへ足す。
    public static func hasExecutableScript(_ html: String) -> Bool {
        let bytes = Array(html.utf8)
        var index = 0
        while let start = bytes[index...].firstIndex(of: UInt8(ascii: "<")) {
            if matches("<!--", in: bytes, at: start) {
                // `<!-->` も閉じたコメントなので、開始記号のハイフンから探す。
                guard let end = find("-->", in: bytes, from: start + 2) else { return false }
                index = end + 3
                continue
            }
            guard isTagStart(bytes, at: start) else {
                index = start + 1
                continue
            }
            // どのタグも `>` まで読み、属性値の中の "<script" や "<!--" を構文と読まない。
            guard let close = tagEnd(in: bytes, from: start + 1) else { return false }
            index = close + 1
            guard let endTag = endTagOfTextOnlyElement(in: bytes, at: start) else { continue }
            let tag = String(bytes: bytes[(start + 1) ..< close], encoding: .utf8) ?? ""
            if matches("<script", in: bytes, at: start), isExecutable(tag: tag) { return true }
            // 中身はタグとして解釈されないので、閉じタグまで飛ばす。
            guard let end = find(endTag, in: bytes, from: close) else { return false }
            index = end + endTag.utf8CodeUnitCount
        }
        return false
    }

    /// 中身がタグやコメントとして解釈されない要素なら、その閉じタグを返す。
    private static func endTagOfTextOnlyElement(in bytes: [UInt8], at start: Int) -> StaticString? {
        let elements: [(open: StaticString, close: StaticString)] = [
            ("<script", "</script"), ("<style", "</style"), ("<title", "</title"), ("<textarea", "</textarea"),
        ]
        return elements.first { element in
            matches(element.open, in: bytes, at: start)
                && isTagNameEnd(bytes, at: start + element.open.utf8CodeUnitCount)
        }?.close
    }

    /// `tag` は `<` と `>` を除いた開始タグ(先頭の要素名は type ではないので結果に影響しない)。
    private static func isExecutable(tag: String) -> Bool {
        let pattern = #/([^\s=\/>"']+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/#
        let type = tag.matches(of: pattern).first { $0.output.1.lowercased() == "type" }
        guard let output = type?.output else { return true }
        let value = (output.2 ?? output.3 ?? output.4 ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return value.isEmpty || value == "module" || javaScriptMIMETypes.contains(value)
    }

    /// WHATWG MIME Sniffing の JavaScript MIME type。
    private static let javaScriptMIMETypes: Set<String> = [
        "application/ecmascript", "application/javascript", "application/x-ecmascript",
        "application/x-javascript", "text/ecmascript", "text/javascript", "text/javascript1.0",
        "text/javascript1.1", "text/javascript1.2", "text/javascript1.3", "text/javascript1.4",
        "text/javascript1.5", "text/jscript", "text/livescript", "text/x-ecmascript",
        "text/x-javascript",
    ]

    /// タグを閉じる `>` の位置。引用符で囲んだ属性値の中の `>` は読み飛ばす。
    /// 引用符とみなすのは `=` の直後だけ(`data-x=it's` の `'` は値の一部)。
    private static func tagEnd(in bytes: [UInt8], from start: Int) -> Int? {
        var quote: UInt8?
        var isValueStart = false
        for index in start ..< bytes.count {
            let byte = bytes[index]
            if let open = quote {
                if byte == open { quote = nil }
            } else if isValueStart, byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") {
                quote = byte
                isValueStart = false
            } else if byte == UInt8(ascii: ">") {
                return index
            } else if !" \t\n\r\u{0C}".utf8.contains(byte) {
                isValueStart = byte == UInt8(ascii: "=")
            }
        }
        return nil
    }

    /// `<` の次が英字か `/` か(本文に書かれた不等号をタグと読まない)。
    private static func isTagStart(_ bytes: [UInt8], at index: Int) -> Bool {
        guard index + 1 < bytes.count else { return false }
        let next = bytes[index + 1]
        return next == UInt8(ascii: "/") || (UInt8(ascii: "a") ... UInt8(ascii: "z")).contains(next | 0x20)
    }

    /// 要素名がそこで終わるか(`<scripted-x>` を script と読まない)。
    private static func isTagNameEnd(_ bytes: [UInt8], at index: Int) -> Bool {
        index < bytes.count && " \t\n\r\u{0C}/>".utf8.contains(bytes[index])
    }

    private static func find(_ token: StaticString, in bytes: [UInt8], from start: Int) -> Int? {
        (start ..< max(start, bytes.count)).first { matches(token, in: bytes, at: $0) }
    }

    /// `token`(小文字の ASCII)が `index` から始まるか。大文字小文字は区別しない。
    private static func matches(_ token: StaticString, in bytes: [UInt8], at index: Int) -> Bool {
        token.withUTF8Buffer { token in
            guard index + token.count <= bytes.count else { return false }
            return token.indices.allSatisfy { offset in
                let byte = bytes[index + offset]
                let isUppercase = (UInt8(ascii: "A") ... UInt8(ascii: "Z")).contains(byte)
                return (isUppercase ? byte | 0x20 : byte) == token[offset]
            }
        }
    }
}
