import Foundation

/// 入力を部分列として照合し、候補ごとのスコアを返す。
///
/// 既存の `SuffixPathMatcher` は「構成要素単位のサフィックス一致で最良 1 件」を返す設計で、
/// 候補リストの表示には使えない。文書内リンク解決の挙動を変えないため照合規則は共有せず、
/// Quick Open 用の照合をここに独立して置く。
///
/// スコアの絶対値に意味はない。加点の大小関係が候補の並び順を決めるためだけに存在する。
public enum FuzzyMatcher {
    /// 一致 1 文字あたりの基礎点。
    private static let matchBase = 10
    /// 直前の一致文字に続けて一致した場合の加点。断片をまとめて打った入力を上位に出す。
    private static let consecutiveBonus = 15
    /// 単語境界(先頭 / `/` `_` `-` `.` ` ` の直後 / キャメルケース境界)での一致の加点。
    private static let boundaryBonus = 12
    /// ファイル名部分だけで一致が成立した場合の加点。
    /// ディレクトリ名に散らばって一致しただけの候補より必ず上位へ来るよう、
    /// 現実的な入力長で他の加点の合計を上回る大きさにしている。
    private static let filenameBonus = 1000

    /// 単語境界と見なす区切り文字。
    private static let separators: Set<Character> = ["/", "_", "-", ".", " "]

    /// `query` が `text` に部分列として現れるなら、最良の対応付けのスコアを返す。
    /// 現れないなら nil。空の入力は「絞り込みなし」としてスコア 0 で一致する。
    ///
    /// 入力に `/` を含む場合はパス全体に照合する。含まない場合はファイル名部分を優先し、
    /// ファイル名だけで一致するならそちらを採って加点する。
    public static func score(query: String, text: String) -> Int? {
        Scorer(query).score(text)
    }

    static func characterScore(query: String, text: String) -> Int? {
        let queryCharacters = Array(query)
        guard !queryCharacters.isEmpty else { return 0 }

        let textCharacters = Array(text)
        let foldedQuery = caseFolded(queryCharacters)
        if let filename = filenameAlignment(
            query: queryCharacters, foldedQuery: foldedQuery, text: textCharacters
        ) {
            return filename.score + filenameBonus
        }
        return bestAlignment(foldedQuery: foldedQuery, text: textCharacters)?.score
    }

    /// `query` が `text` に部分列として現れるときの、一致した `text` の文字インデックス集合。
    /// 強調表示(ハイライト)用。`score(query:text:)` と全く同じ基準で最適アライメントを求めるため、
    /// 画面上の強調位置はスコアリングが実際に採用したマッチ位置と常に一致する。並び・スコアには
    /// 影響しない読み出し専用の補助(一致しなければ空)。
    public static func matchedIndices(query: String, text: String) -> [Int] {
        let queryCharacters = Array(query)
        let foldedQuery = caseFolded(queryCharacters)
        guard !foldedQuery.isEmpty else { return [] }

        let textCharacters = Array(text)
        if let filename = filenameAlignment(
            query: queryCharacters, foldedQuery: foldedQuery, text: textCharacters
        ) {
            return filename.indices
        }
        return bestAlignment(foldedQuery: foldedQuery, text: textCharacters)?.indices ?? []
    }

    /// ファイル名部分だけで一致が成立するときの最適アライメント。インデックスはパス全体の
    /// 座標へオフセット済み。入力が `/` を含む場合はパス全体で照合すべきなので常に nil。
    private static func filenameAlignment(
        query: [Character], foldedQuery: [Character], text: [Character]
    ) -> Alignment? {
        guard !query.contains("/") else { return nil }
        guard let filenameStart = filenameStartIndex(of: text) else { return nil }
        guard let alignment = bestAlignment(
            foldedQuery: foldedQuery, text: Array(text[filenameStart...])
        ) else { return nil }
        return Alignment(
            score: alignment.score, indices: alignment.indices.map { $0 + filenameStart }
        )
    }

    // MARK: - Private

    /// 最適アライメントの結果。スコアと、採用した `text` 側の一致位置集合(昇順)。
    private struct Alignment {
        let score: Int
        let indices: [Int]
    }

    /// 大文字小文字を無視するための唯一の畳み込み。部分列判定と DP の双方がこの結果を使い、
    /// 照合ごとに文字単位で `lowercased()` の String を作り直す割り当てを避ける。
    /// `Character($0.lowercased())` は結果が 1 書記素でないと trap するため、
    /// 先頭書記素を採り(無ければ元の文字)安全側に倒す。
    private static func caseFolded(_ characters: [Character]) -> [Character] {
        characters.map { $0.lowercased().first ?? $0 }
    }

    /// 最後の `/` の次の位置。`/` が無ければ先頭。構成要素を持たない文字列では nil。
    private static func filenameStartIndex(of text: [Character]) -> Int? {
        guard !text.isEmpty else { return nil }
        guard let lastSlash = text.lastIndex(of: "/") else { return 0 }
        let start = lastSlash + 1
        return start < text.count ? start : nil
    }

    /// 部分列としての対応付けのうち最良のもの(スコアと一致位置)。部分列でなければ nil。
    ///
    /// 貪欲に左から詰めると「後ろに出てくる連続一致」を取り逃すため、
    /// query × text の動的計画法で最良の対応付けを選ぶ。採用したアライメントの一致位置を
    /// バックポインタで復元して返すので、ハイライトはスコアリングと同じ位置を必ず指す。
    /// text 長に比例した事前の部分列判定で大半の候補を弾いてから DP に入る。
    private static func bestAlignment(foldedQuery: [Character], text: [Character]) -> Alignment? {
        // fold は 1 度だけ。部分列判定と DP のマッチング比較の双方でこの配列を使う。
        let folded = caseFolded(text)
        guard isSubsequence(query: foldedQuery, text: folded) else { return nil }

        // 単語境界(キャメルケース)判定は大小を見るため、畳み込み前の text を使う。
        let boundaries = (0 ..< text.count).map { isWordBoundary(text, at: $0) }
        let table = alignmentTable(foldedQuery: foldedQuery, foldedText: folded, boundaries: boundaries)

        // 最終 query 行の最良位置(最大値と、それを最初に与える位置)。前置最大の末尾がそれに当たる。
        let lastRowMaximum = prefixMaxima(of: table.lastRow)
        guard let score = lastRowMaximum.values.last ?? nil else { return nil }
        let end = lastRowMaximum.arguments.last ?? -1
        return Alignment(score: score, indices: backtrack(parent: table.parent, from: end))
    }

    /// `previous[0...j]` の最大値と、その値を最初に与える位置(argmax)。どちらも j ごとの配列。
    private struct PrefixMaxima {
        let values: [Int?]
        let arguments: [Int]
    }

    /// query × text の DP を埋め、最終 query 行のスコアと、全行のバックポインタを返す。
    ///
    /// `lastRow[j]` = query 全体を text[j] で終える形に対応付けた最良スコア(不可なら nil)。
    /// `parent[q][j]` = query[q] を text[j] に一致させたときの、直前の query 文字の一致位置。
    /// 先頭 query 文字なら -1。バックトラックで採用アライメントを復元するために保持する。
    private static func alignmentTable(
        foldedQuery: [Character], foldedText: [Character], boundaries: [Bool]
    ) -> (lastRow: [Int?], parent: [[Int]]) {
        let textCount = foldedText.count
        // previous[j] = query の 1 つ前までを text[j] で終える形に対応付けた最良スコア。
        var previous = [Int?](repeating: nil, count: textCount)
        var current = [Int?](repeating: nil, count: textCount)
        var parent = [[Int]](repeating: [Int](repeating: -1, count: textCount), count: foldedQuery.count)

        for queryIndex in foldedQuery.indices {
            let queryCharacter = foldedQuery[queryIndex]
            // 非連続の対応付けを O(1) で引くための前置最大。先頭 query 文字では直前が無いので不要。
            let prefixMaximum = queryIndex > 0 ? prefixMaxima(of: previous) : nil
            for textIndex in 0 ..< textCount {
                guard foldedText[textIndex] == queryCharacter else {
                    current[textIndex] = nil
                    continue
                }
                let characterScore = matchBase + (boundaries[textIndex] ? boundaryBonus : 0)
                guard let prefixMaximum else {
                    current[textIndex] = characterScore
                    continue
                }
                let step = bestStep(
                    to: textIndex, characterScore: characterScore, previous: previous, prefixMaximum: prefixMaximum
                )
                current[textIndex] = step?.score
                parent[queryIndex][textIndex] = step?.parent ?? -1
            }
            swap(&previous, &current)
        }
        return (previous, parent)
    }

    /// `values` の前置最大と argmax。同値なら先に現れた位置を採る。
    private static func prefixMaxima(of values: [Int?]) -> PrefixMaxima {
        var maxima = [Int?](repeating: nil, count: values.count)
        var arguments = [Int](repeating: -1, count: values.count)
        var running: Int?
        var runningArgument = -1
        for index in values.indices {
            if let candidate = values[index], running == nil || candidate > running! {
                running = candidate
                runningArgument = index
            }
            maxima[index] = running
            arguments[index] = runningArgument
        }
        return PrefixMaxima(values: maxima, arguments: arguments)
    }

    /// query 文字を text[textIndex] に一致させるときの、直前の一致からの最良の繋ぎ方。
    /// 間を空ける場合と直前の文字に続ける場合を比べ、同点なら間を空ける方を採る。繋げなければ nil。
    private static func bestStep(
        to textIndex: Int, characterScore: Int, previous: [Int?], prefixMaximum: PrefixMaxima
    ) -> (score: Int, parent: Int)? {
        var best: (score: Int, parent: Int)?
        // 間を空けて続ける場合。直前の一致は textIndex - 2 以前で終わっている。
        if textIndex >= 2, let gapped = prefixMaximum.values[textIndex - 2] {
            best = (gapped + characterScore, prefixMaximum.arguments[textIndex - 2])
        }
        // 直前の文字に続けて一致する場合。
        if textIndex >= 1, let consecutive = previous[textIndex - 1] {
            let candidate = consecutive + characterScore + consecutiveBonus
            if best == nil || candidate > best!.score {
                best = (candidate, textIndex - 1)
            }
        }
        return best
    }

    /// 最終 query 文字の一致位置 `end` から parent を辿り、採用アライメントの一致位置を昇順で返す。
    private static func backtrack(parent: [[Int]], from end: Int) -> [Int] {
        var indices: [Int] = []
        indices.reserveCapacity(parent.count)
        var queryIndex = parent.count - 1
        var textIndex = end
        while queryIndex >= 0, textIndex >= 0 {
            indices.append(textIndex)
            textIndex = parent[queryIndex][textIndex]
            queryIndex -= 1
        }
        indices.reverse()
        return indices
    }

    /// `query` が `text` の部分列か。両者は `caseFolded` 済みで渡されるため、
    /// ここでは文字を直接比較するだけ(照合ごとの String 生成をしない)。
    private static func isSubsequence(query: [Character], text: [Character]) -> Bool {
        var queryIndex = 0
        for character in text {
            guard queryIndex < query.count else { break }
            if character == query[queryIndex] {
                queryIndex += 1
            }
        }
        return queryIndex == query.count
    }

    /// 先頭、区切り文字の直後、または小文字/数字から大文字へ変わる位置か。
    private static func isWordBoundary(_ text: [Character], at index: Int) -> Bool {
        guard index > 0 else { return true }
        let previous = text[index - 1]
        if separators.contains(previous) { return true }
        return (previous.isLowercase || previous.isNumber) && text[index].isUppercase
    }
}

extension FuzzyMatcher {
    /// Quick Open は候補全件を採点するが、一致位置の復元は表示する行だけでよい。
    struct Scorer {
        private let query: String
        private let bytes: [UInt8]?
        private let preferFilename: Bool

        init(_ query: String) {
            self.query = query
            preferFilename = !query.contains("/")
            bytes = query.utf8.allSatisfy(Self.simple) ? Array(query.lowercased().utf8) : nil
        }

        /// CRLF は 2 バイトで 1 Character。非 ASCII と同じく Character 版に任せる。
        private static func simple(_ byte: UInt8) -> Bool {
            byte < 128 && byte != UInt8(ascii: "\r")
        }

        func score(_ text: String) -> Int? {
            if query.isEmpty { return 0 }
            guard let bytes, text.utf8.allSatisfy(Self.simple) else {
                return characterScore(query: query, text: text)
            }
            let path = Array(text.utf8)
            if preferFilename {
                let start = path.lastIndex(of: UInt8(ascii: "/")).map { $0 + 1 } ?? 0
                if let score = bestScore(bytes, in: path[start...]) {
                    return score + filenameBonus
                }
                if start == 0 { return nil }
            }
            return bestScore(bytes, in: path[...])
        }

        /// alignmentTable と同じ漸化式。直前の位置で終わった点とそれ以前の最高点を
        /// 分けて持ち、親位置の表を作らない。0 は一致なし（一致の点は必ず正）。
        private func bestScore(_ query: [UInt8], in path: ArraySlice<UInt8>) -> Int? {
            guard query.count <= path.count else { return nil }
            var scores = [Int](repeating: 0, count: path.count)
            var best = 0
            for (row, target) in query.enumerated() {
                var previous = 0
                var earlier = 0
                best = 0
                for (column, byte) in path.enumerated() {
                    let old = scores[column]
                    let upper = (UInt8(ascii: "A") ... UInt8(ascii: "Z")).contains(byte)
                    let prior = max(earlier, previous > 0 ? previous + consecutiveBonus : 0)
                    let folded = upper ? byte + (UInt8(ascii: "a") - UInt8(ascii: "A")) : byte
                    if folded == target, row == 0 || prior > 0 {
                        let offset = path.startIndex + column
                        let boundary = column == 0 || isBoundary(after: path[offset - 1], upper: upper)
                        scores[column] = prior + matchBase + (boundary ? boundaryBonus : 0)
                        best = max(best, scores[column])
                    } else {
                        scores[column] = 0
                    }
                    earlier = max(earlier, previous)
                    previous = old
                }
                if best == 0 { return nil }
            }
            return best
        }

        private func isBoundary(after byte: UInt8, upper: Bool) -> Bool {
            switch byte {
            case UInt8(ascii: "/"), UInt8(ascii: "_"), UInt8(ascii: "-"), UInt8(ascii: "."), UInt8(ascii: " "): true
            case UInt8(ascii: "a") ... UInt8(ascii: "z"), UInt8(ascii: "0") ... UInt8(ascii: "9"): upper
            default: false
            }
        }
    }
}
