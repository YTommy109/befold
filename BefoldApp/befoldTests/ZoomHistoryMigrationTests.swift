@testable import befold
@testable import BefoldCore
@testable import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// `SettingsMigration` の版 3: 順序の無い旧辞書 `ViewerZoomLevels` を、並びを持つ
/// `ViewerZoomHistory` へ写す(TASK-945.5)。
@Suite
@MainActor
struct ZoomHistoryMigrationTests {
    private let legacyKey = "ViewerZoomLevels"
    private let first = URL(fileURLWithPath: "/mock/a.md")
    private let second = URL(fileURLWithPath: "/mock/b.md")

    @Test("旧値あり: 倍率を引き継ぎ、旧キーは消える")
    func migratesLegacyZoomLevels() {
        let storage = InMemoryKeyValueStorage()
        storage.set([first.normalizedPathKey: 1.25, second.normalizedPathKey: 0.75], forKey: legacyKey)

        SettingsMigration.migrateZoomLevelsToHistory(storage: storage)

        let store = ZoomStore(storage: storage)
        #expect(store.zoom(for: first) == 1.25)
        #expect(store.zoom(for: second) == 0.75)
        #expect(storage.object(forKey: legacyKey) == nil)
    }

    @Test("旧値なし: 何も書かない")
    func writesNothingWithoutLegacyValues() {
        let storage = InMemoryKeyValueStorage()

        SettingsMigration.migrateZoomLevelsToHistory(storage: storage)

        #expect(storage.dictionaryRepresentation().isEmpty)
    }

    @Test("移行済み(新キーあり): 新キーを上書きせず、旧キーは消える")
    func keepsHistoryAndRemovesStaleLegacyKey() {
        let storage = InMemoryKeyValueStorage()
        ZoomStore(storage: storage).setZoom(1.5, for: first)
        storage.set([first.normalizedPathKey: 0.5], forKey: legacyKey)

        SettingsMigration.migrateZoomLevelsToHistory(storage: storage)

        #expect(ZoomStore(storage: storage).zoom(for: first) == 1.5)
        #expect(storage.object(forKey: legacyKey) == nil)
    }
}
