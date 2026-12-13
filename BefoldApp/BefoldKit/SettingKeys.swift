import Foundation

/// befold が保存する設定の宣言(TASK-945.1)。
///
/// 宣言はこのファイルとアプリ側の `SettingKeys+App.swift` の 2 か所にだけ置く。
/// 2 つに分かれるのはモジュール境界のため(値がアプリ target の型である設定は
/// BefoldKit から宣言できない)。キー名の重複と廃止キーとの衝突は
/// `scripts/check-setting-keys.sh` が両ファイルから名前を拾って検査する。
public enum SettingKeys {
    /// `SettingsMigration` が済ませた版。未設定は 0(移行前)。
    public static let settingsSchemaVersion = AppSetting<Int>.int("SettingsSchemaVersion", default: 0)

    // MARK: - ブックマーク

    public static let bookmarks = AppSetting<BookmarkLibrary>.json("Bookmarks", default: BookmarkLibrary())
    /// 旧形式(パスの配列)。読むのは `SettingsMigration` の版 2 だけで、読んだら消す。
    public static let legacyBookmarkedPaths = AppSetting<[String]>.stringArray("BookmarkedPaths")

    // MARK: - 検索オプション

    public static let findCaseSensitive = AppSetting<Bool>.bool("FindCaseSensitive", default: false)
    public static let findWholeWord = AppSetting<Bool>.bool("FindWholeWord", default: false)
    public static let findUseRegex = AppSetting<Bool>.bool("FindUseRegex", default: false)
}
