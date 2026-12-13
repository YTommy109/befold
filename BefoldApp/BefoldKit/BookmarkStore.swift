import Foundation

/// ブックマーク(`BookmarkLibrary`)を UserDefaults に永続化するストア。
/// GUI(befold)・CLI(befold-cli)双方から同じ実装を使う(befold-cli は `UserDefaults(suiteName:)`
/// で GUI アプリのバンドル ID を指定して同じ永続化領域を参照する)。
/// Recent と異なりユーザーの明示操作でのみ増減するため、上限による自動プルーニングは行わない。
///
/// 操作の中身は値型 `BookmarkLibrary` にあり、この型は「読む → 1 操作 → 書く」だけを担う。
///
/// **デコード済みの値をメモリに持つ。** `isBookmarked` は `validateMenuItem` やツールバーの
/// 再同期から高頻度で呼ばれるため、そのたびに JSON をデコードしない。前提は「同一プロセスで
/// 書くのはこのインスタンスだけ」——GUI では `AppStores` が 1 個だけ持ち、CLI は GUI 起動中は
/// 書かず転送する(`CLIBookmarkRouter`)。別インスタンスが同じ defaults へ書く構成にしたら
/// この前提が破れるので、その場合はここを毎回読む形へ戻すこと。
@MainActor
public final class BookmarkStore {
    // 旧形式 `SettingKeys.legacyBookmarkedPaths` は `init` で一度だけ移行し、必ず消す。
    // `SettingKeys.bookmarks` もエントリの配列順に意味を持たせた(手動の並び。TASK-620.3)ため、
    // 印の無い値は同じ移行で表示名順へ並べ直す。

    private let storage: any KeyValueStorage
    private var cached: BookmarkLibrary?

    public init(storage: any KeyValueStorage) {
        self.storage = storage
        Self.migrateIfNeeded(storage: storage)
    }

    /// 現在のブックマーク全体。表示や一覧の組み立てはこの値から行う。
    public func library() -> BookmarkLibrary {
        if let cached { return cached }
        let loaded = storage.value(SettingKeys.bookmarks)
        cached = loaded
        return loaded
    }

    /// 指定 URL がブックマーク済みかどうかを返す。
    public func isBookmarked(_ url: URL) -> Bool {
        library().contains(url)
    }

    /// 指定 URL をブックマークに追加する。既に追加済みなら何もしない(冪等)。
    /// `befold --bookmark` から(GUI 起動中は転送経由で)呼ばれる。追加先は常にルート直下・別名なし。
    public func add(_ url: URL) {
        add(url, toFolder: [])
    }

    /// 指定フォルダーの直下へ追加する(Bookmark Editor へのドロップ用)。規則は `BookmarkLibrary.add(_:to:)`。
    public func add(_ url: URL, toFolder folder: [String]) {
        mutate { $0.add(url, to: folder) }
    }

    /// ブックマークできる対象か。**フォルダー(ディレクトリ)はブックマークできない**——ウィンドウ側の
    /// トグルがフォルダー一覧の表示中は無効なのと同じ仕様(TASK-621)。パスを外から受け取る入口
    /// (Bookmark Editor へのドロップ・`befold --bookmark`)がこの 1 つで弾く。⌘D は提示中の文書にしか
    /// 効かないので通らない。stat を伴うため、表示の経路からは呼ばない。
    public nonisolated static func canBookmark(_ url: URL, fileReader: any FileReading) -> Bool {
        !fileReader.isDirectory(at: url)
    }

    /// ブックマークの有無を反転させる。
    public func toggle(_ url: URL) {
        if isBookmarked(url) {
            remove(url)
        } else {
            add(url)
        }
    }

    /// 指定 URL をブックマークから取り除く。未登録なら何もしない(冪等)。
    /// 開けないファイル(削除済み・移動済み)をユーザーが明示的に外す経路が使う。
    public func remove(_ url: URL) {
        mutate { $0.remove(url) }
    }

    /// 指定 URL 群をまとめて取り除く。書き込みは 1 回で、取り除く対象が 1 件も無ければ書かない。
    public func removeAll(_ urls: [URL]) {
        mutate { $0.removeAll(urls) }
    }

    /// ブックマーク済みの URL を返す(全フォルダーを平坦化した保存順。表示時にソートする)。
    public func bookmarkedURLs() -> [URL] {
        library().urls
    }

    /// 別名を設定する。空なら別名なしに戻す。未登録の URL には何もしない。
    public func setAlias(_ alias: String?, for url: URL) {
        mutate { $0.setAlias(alias, for: url) }
    }

    /// rename / move をブックマーク状態に反映する。ブックマークされていなければ何もしない。
    /// パスだけが変わり、別名と所属フォルダーは保たれる。
    public func noteRenamed(from oldURL: URL, to newURL: URL) {
        mutate { $0.replace(oldURL, with: newURL) }
    }

    // MARK: - フォルダー(規則は BookmarkLibrary の同名メソッドを参照)

    @discardableResult
    public func createFolder(named name: String, in parent: [String]) -> Bool {
        mutate { $0.createFolder(named: name, in: parent) }
    }

    @discardableResult
    public func renameFolder(at path: [String], to name: String) -> Bool {
        mutate { $0.renameFolder(at: path, to: name) }
    }

    @discardableResult
    public func deleteFolder(at path: [String]) -> Bool {
        mutate { $0.deleteFolder(at: path) }
    }

    /// 規則は `BookmarkLibrary.move(_:to:before:)`。
    @discardableResult
    public func move(_ url: URL, toFolder folder: [String], before sibling: URL? = nil) -> Bool {
        mutate { $0.move(url, to: folder, before: sibling) }
    }

    public func setFolderExpanded(_ isExpanded: Bool, at path: [String]) {
        mutate { $0.setExpanded(isExpanded, for: path) }
    }

    // MARK: - Private

    /// 1 操作を適用し、値が変わったときだけ書く。操作の戻り値(成否など)はそのまま返す。
    private func mutate<T>(_ body: (inout BookmarkLibrary) -> T) -> T {
        let before = library()
        var after = before
        let result = body(&after)
        if after != before {
            storage.set(after, for: SettingKeys.bookmarks)
            cached = after
        }
        return result
    }

    /// 未保存とデコード不能はどちらも空として読む。フィールドは optional でしか足さない方針
    /// (`BookmarkEntry` の doc)なので、デコード不能は本来到達しない。
    private static func migrateIfNeeded(storage: any KeyValueStorage) {
        defer { storage.remove(SettingKeys.legacyBookmarkedPaths) }
        let stored: BookmarkLibrary
        if storage.hasValue(SettingKeys.bookmarks) {
            stored = storage.value(SettingKeys.bookmarks)
        } else if case let .decoded(paths) = storage.load(SettingKeys.legacyBookmarkedPaths) {
            stored = BookmarkLibrary.migrated(fromPaths: paths)
        } else {
            return
        }
        guard stored.hasManualOrder != true else { return }
        storage.set(stored.orderedManually(), for: SettingKeys.bookmarks)
    }
}
