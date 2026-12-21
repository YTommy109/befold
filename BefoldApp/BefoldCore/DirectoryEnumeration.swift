import Foundation

/// ディレクトリ列挙・分類・ソートと「先頭の対応ファイル」判定の単一の実装元。
///
/// GUI サイドバー(`DirectoryLister`)と CLI/オープン経路(`SupportedFileResolver`)が
/// それぞれ FileManager を直接叩くと、隠しファイルの扱い・ソート順・
/// 「フォルダを開いたとき最初に開くファイル」の判定がドリフトする。
/// 列挙まわりはここに集約し、双方はここへ委譲すること。
public enum DirectoryEnumeration {
    /// ディレクトリ直下のエントリを列挙し、フォルダーとファイルに分類して
    /// それぞれファイル名の localizedStandardCompare 昇順で返す。
    /// 実体が存在しないダングリングシンボリックリンク等の非通常エントリも files に算入する
    /// (サイレントに一覧から消さず、開こうとした時点で既存のオープン/エラー表示フローに委譲する)。
    /// **列挙に失敗した場合は nil を返す**(権限が無い・消えた・ディレクトリでない)。
    /// 空の組を返して握り潰さないのが要点で、`([], [])` は「読めて、中身が空だった」
    /// だけを意味する。両者を同じ値にすると、呼び出し側は権限の無いフォルダを
    /// 「空のフォルダ」として確定表示するしかなくなる(TASK-404)。
    /// 区別が要らない呼び出し側は、**その場で明示的に畳んで理由を書く**こと。
    public static func sortedContents(
        in directory: URL,
        showHiddenFiles: Bool = false,
        fileReader: any FileReading
    ) -> (folders: [URL], files: [URL])? {
        guard let items = sortedItems(
            in: directory, showHiddenFiles: showHiddenFiles, fileReader: fileReader
        ) else { return nil }
        return (items.folders.map(\.url), items.files.map(\.url))
    }

    /// 並べ替えと行の組み立てで同じ名前・属性を使う。次の列挙には持ち越さない。
    public struct Item: Sendable {
        public let url: URL
        public let name: String
        public let isDirectory: Bool
        public let isSymbolicLink: Bool?
    }

    public static func sortedItems(
        in directory: URL, showHiddenFiles: Bool, fileReader: any FileReading
    ) -> (folders: [Item], files: [Item])? {
        let options: FileManager.DirectoryEnumerationOptions = showHiddenFiles ? [] : [.skipsHiddenFiles]
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: options
        ) else { return nil }

        var folders: [Item] = []
        var files: [Item] = []
        let useAttributes = fileReader is DefaultFileReader
        for url in contents {
            let attributes = try? url.resourceValues(forKeys: keys)
            // リンク先の種別、属性が得られない場合、注入した読み手の判定は従来どおり。
            let cached = useAttributes && attributes?.isSymbolicLink == false ? attributes?.isDirectory : nil
            let item = Item(
                url: url, name: url.lastPathComponent,
                isDirectory: cached ?? fileReader.isDirectory(at: url), isSymbolicLink: attributes?.isSymbolicLink
            )
            if item.isDirectory {
                folders.append(item)
            } else {
                files.append(item)
            }
        }
        func precedes(_ lhs: Item, _ rhs: Item) -> Bool {
            lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        folders.sort(by: precedes)
        files.sort(by: precedes)
        return (folders, files)
    }

    /// ディレクトリ直下の非ディレクトリエントリを、ファイル名の自然順でソートして返す。
    /// 列挙に失敗した場合は nil(`sortedContents` と同じ意味)。
    public static func sortedFiles(
        in directory: URL,
        showHiddenFiles: Bool = false,
        fileReader: any FileReading
    ) -> [URL]? {
        sortedContents(in: directory, showHiddenFiles: showHiddenFiles, fileReader: fileReader)?.files
    }

    /// 「フォルダを開いたとき最初に開くファイル」の選択規則の単一の実装元。
    /// 対応形式を優先し、無ければ先頭のファイルにフォールバックする。
    static func fileToOpen(from files: [URL]) -> URL? {
        files.firstSupported() ?? files.first
    }
}

public extension Array {
    /// ファイル名順にソート済みの 2 列を、順序を保ったままひと続きにする。
    ///
    /// `sortedContents` は既にフォルダー・ファイルそれぞれをソートして返す。
    /// 連結してソートし直すと、ロケール依存で重い localizedStandardCompare を
    /// O(n log n) 回払い直すことになるため、比較 O(n) のマージで済ませる。
    ///
    /// - Parameter name: 比較に使うファイル名(URL なら lastPathComponent)。
    static func mergedByFileName(
        _ lhs: [Element], _ rhs: [Element], name: (Element) -> String
    ) -> [Element] {
        var merged: [Element] = []
        merged.reserveCapacity(lhs.count + rhs.count)
        var left = lhs.makeIterator()
        var right = rhs.makeIterator()
        var pendingLeft = left.next()
        var pendingRight = right.next()
        while let leftElement = pendingLeft, let rightElement = pendingRight {
            // 同順(orderedSame)のときは左を先に出し、連結の前後関係を保つ。
            if name(rightElement).localizedStandardCompare(name(leftElement)) == .orderedAscending {
                merged.append(rightElement)
                pendingRight = right.next()
            } else {
                merged.append(leftElement)
                pendingLeft = left.next()
            }
        }
        while let leftElement = pendingLeft {
            merged.append(leftElement)
            pendingLeft = left.next()
        }
        while let rightElement = pendingRight {
            merged.append(rightElement)
            pendingRight = right.next()
        }
        return merged
    }
}

extension [URL] {
    /// ファイル名(lastPathComponent)の localizedStandardCompare 昇順ソート。
    /// 列挙結果の並びを一箇所に固定するため、呼び出し側で個別に sorted を書かない。
    public func sortedByFileName() -> [URL] {
        // URL のデコードは比較ごとではなく、各項目につき一度で済ませる。
        map { (url: $0, name: $0.lastPathComponent) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map(\.url)
    }

    fileprivate func firstSupported() -> URL? {
        first(where: FileType.isSupported)
    }
}
