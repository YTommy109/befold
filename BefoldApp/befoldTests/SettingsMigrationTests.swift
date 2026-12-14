@testable import befold
@testable import BefoldCore
@testable import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 移行の表が版数で 1 度だけ走ること(TASK-945.4)。各段の中身は
/// `RetiredDisplayStateKeysTests`(版 1)と `BookmarkStoreMigrationTests`(版 2)が見る。
///
/// 段が走ったかは、段が消すはずの旧キーが残っているかで観測する。
@Suite
@MainActor
struct SettingsMigrationTests {
    private let versionKey = "SettingsSchemaVersion"
    private let retiredKey = "WindowFrames"
    private let legacyBookmarksKey = "BookmarkedPaths"
    private let note = URL(fileURLWithPath: "/mock/docs/note.md")

    @Test("版 0 で旧値あり: すべての段が走り、版は最新になる")
    func runsEveryStepFromVersionZero() {
        let storage = InMemoryKeyValueStorage()
        storage.set(["/mock/a.md": "0 0 900 700 0 0 1920 1080"], forKey: retiredKey)
        storage.set([note.path], forKey: legacyBookmarksKey)

        SettingsMigration.run(on: storage)

        #expect(storage.object(forKey: retiredKey) == nil)
        #expect(storage.object(forKey: legacyBookmarksKey) == nil)
        #expect(BookmarkStore(storage: storage).bookmarkedURLs() == [note])
        #expect(storage.object(forKey: versionKey) as? Int == SettingsMigration.steps.count)
    }

    @Test("旧値なし: 版だけを書き、他のキーに触らない")
    func writesOnlyTheVersionWithoutLegacyValues() {
        let storage = InMemoryKeyValueStorage()
        storage.set([note.path], forKey: "RecentDocumentPaths")

        SettingsMigration.run(on: storage)

        #expect(Set(storage.dictionaryRepresentation().keys) == ["RecentDocumentPaths", versionKey])
        #expect(storage.object(forKey: versionKey) as? Int == SettingsMigration.steps.count)
    }

    /// 済んだ版は再実行しない。段が走れば消えるはずの旧キーが、そのまま残る。
    @Test("版が最新: どの段も走らない")
    func skipsEveryStepAtTheLatestVersion() {
        let storage = InMemoryKeyValueStorage()
        SettingsMigration.run(on: storage)
        storage.set(["/mock/a.md": "0 0 900 700 0 0 1920 1080"], forKey: retiredKey)
        storage.set([note.path], forKey: legacyBookmarksKey)

        SettingsMigration.run(on: storage)

        #expect(storage.object(forKey: retiredKey) != nil)
        #expect(storage.object(forKey: legacyBookmarksKey) != nil)
    }

    @Test("版 1 まで済み: 版 2 の段だけが走る")
    func runsOnlyTheStepsAfterTheStoredVersion() {
        let storage = InMemoryKeyValueStorage()
        storage.set(1, forKey: versionKey)
        storage.set(["/mock/a.md": "0 0 900 700 0 0 1920 1080"], forKey: retiredKey)
        storage.set([note.path], forKey: legacyBookmarksKey)

        SettingsMigration.run(on: storage)

        #expect(storage.object(forKey: retiredKey) != nil)
        #expect(storage.object(forKey: legacyBookmarksKey) == nil)
        #expect(BookmarkStore(storage: storage).bookmarkedURLs() == [note])
    }

    /// 移行は `BookmarkStore.init` の外にあるので、ストアより先に走る順序は呼び手が守る。
    /// GUI の呼び手 `AppStores` がその順序を破ると、旧形式の利用者のブックマークが空で読まれる。
    @Test("AppStores を作ると、ブックマークは移行済みの値で読める")
    func appStoresMigratesBeforeTheBookmarkStoreReads() {
        let storage = InMemoryKeyValueStorage()
        storage.set([note.path], forKey: legacyBookmarksKey)

        let stores = AppStores(storage: storage)

        #expect(stores.bookmarkStore.bookmarkedURLs() == [note])
    }
}
