import Foundation

/// 保存済みの設定を今の形へ写す移行の表(TASK-945.4)。
///
/// `steps` の添字 + 1 が版数で、`SettingKeys.settingsSchemaVersion` に済んだ版を記録する。
/// `run(on:)` はその版より後の段だけを順に実行するので、各段は 1 度しか走らない。
/// 段を足すときは**末尾に追加するだけ**にする(並べ替え・削除をすると、済んだ版の意味がずれる)。
///
/// GUI(`AppStores`)と CLI(`--bookmark` を本体未起動で書くとき)の両方が、ストアを作る前に呼ぶ。
/// 両者は同じ defaults 領域を指すので、版数も 1 つを共有する。
///
/// 既知の限界: 移行後に古い版へ戻して旧形式を書かせ、また新しい版へ戻すと、済んだ段は走らない。
/// ダウングレードは想定しない。
@MainActor
public enum SettingsMigration {
    public static func run(on storage: any KeyValueStorage) {
        let done = storage.value(SettingKeys.settingsSchemaVersion)
        guard done < steps.count else { return }
        for step in steps[max(done, 0)...] {
            step(storage)
        }
        storage.set(steps.count, for: SettingKeys.settingsSchemaVersion)
    }

    static let steps: [@MainActor (any KeyValueStorage) -> Void] = [
        removeRetiredDisplayStateKeys,
        migrateBookmarks,
        migrateZoomLevelsToHistory,
    ]

    // MARK: - 版 1: 永続化をやめた表示状態のキーを消す

    /// 永続化をやめた表示状態(スクロール位置・表示モード)が使っていたキーを消す。
    ///
    /// **移行はしない。** 移行先が無い(永続化そのものをやめた = TASK-565)。読み手が 0 に
    /// なったキーを残すと、次に同名のキーを再利用したとき誤って読まれる
    /// (`.claude/rules/userdefaults.md`)。
    ///
    /// `ViewerSourceModes` / `SourceDiffEnabled` は、消えた `DisplayModeStore` の
    /// 一度きり移行が掃除していた旧キー。
    ///
    /// `WindowFrames` はファイル単位のウィンドウ寸法(TASK-583 で廃止)。**移行しない**——
    /// 記録は実測 104 件あったが、そのどれを「アプリ全体で 1 個」の値に選ぶかに根拠が無い。
    ///
    /// `SidebarCollapsedStates` はファイル単位のサイドバー開閉(TASK-909 で廃止)。**移行しない**——
    /// `WindowFrames` と同じ理由で、全体の値は `SidebarLastToggledCollapsed` に既にある。
    static func removeRetiredDisplayStateKeys(from storage: any KeyValueStorage) {
        for key in retiredDisplayStateKeys {
            storage.removeObject(forKey: key)
        }
    }

    /// **凍結した一覧。** 足しても版 1 を済ませた利用者には届かない。次に廃止するキーは、
    /// 末尾に新しい段を足し、その段の一覧も `retired…Keys` という名前で置く
    /// (`scripts/check-setting-keys.sh` がこの形の名前の配列をすべて拾い、現役のキーとの同名を落とす)。
    static let retiredDisplayStateKeys = [
        "ViewerScrollPositions.rendered",
        "ViewerScrollPositions.source",
        "ViewerDisplayModes",
        "ViewerSourceModes",
        "SourceDiffEnabled",
        "WindowFrames",
        "SidebarCollapsedStates",
    ]

    // MARK: - 版 2: ブックマーク

    /// 旧形式 `SettingKeys.legacyBookmarkedPaths`(パスの配列)を `SettingKeys.bookmarks` へ写し、必ず消す。
    /// `SettingKeys.bookmarks` もエントリの配列順に意味を持たせた(手動の並び。TASK-620.3)ため、
    /// 印の無い値は表示名順へ並べ直す。
    ///
    /// 未保存とデコード不能はどちらも空として読む。フィールドは optional でしか足さない方針
    /// (`BookmarkEntry` の doc)なので、デコード不能は本来到達しない。
    static func migrateBookmarks(storage: any KeyValueStorage) {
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

    // MARK: - 版 3: ファイルごとの倍率に並びを持たせる

    /// 旧形式 `SettingKeys.legacyViewerZoomLevels`(順序の無い辞書)を `SettingKeys.viewerZoomHistory` へ写し、必ず消す。
    ///
    /// 旧形式には書いた時刻が無いので、並びは決められない。決定的にするためパス順に並べる。
    /// 上限を超える分は、次に倍率を書いたとき `ZoomStore` が切る(上限はアプリ側の値なのでここでは切らない)。
    static func migrateZoomLevelsToHistory(storage: any KeyValueStorage) {
        defer { storage.remove(SettingKeys.legacyViewerZoomLevels) }
        guard !storage.hasValue(SettingKeys.viewerZoomHistory) else { return }
        let legacy = storage.value(SettingKeys.legacyViewerZoomLevels)
        guard !legacy.isEmpty else { return }
        let entries = legacy.sorted { $0.key < $1.key }.map { PathKeyedEntry(path: $0.key, value: $0.value) }
        storage.set(entries, for: SettingKeys.viewerZoomHistory)
    }
}
