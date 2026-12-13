@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@Suite
@MainActor
struct ZoomStoreTests {
    @Test
    func zoomIsDefaultWhenUnsaved() {
        let store = ZoomStore(storage: InMemoryKeyValueStorage())

        #expect(store.zoom(for: URL(fileURLWithPath: "/tmp/diagram.mmd")) == 1.0)
    }

    @Test
    func setZoomPersistsPerFileAcrossInstances() {
        let storage = InMemoryKeyValueStorage()
        let url = URL(fileURLWithPath: "/tmp/diagram.mmd")

        ZoomStore(storage: storage).setZoom(1.5, for: url)

        #expect(ZoomStore(storage: storage).zoom(for: url) == 1.5)
    }

    @Test
    func zoomsAreIndependentPerFile() {
        let storage = InMemoryKeyValueStorage()
        let first = URL(fileURLWithPath: "/tmp/first.mmd")
        let second = URL(fileURLWithPath: "/tmp/second.md")
        let store = ZoomStore(storage: storage)

        store.setZoom(0.75, for: first)
        store.setZoom(2.0, for: second)

        #expect(store.zoom(for: first) == 0.75)
        #expect(store.zoom(for: second) == 2.0)
    }

    /// 保存値は読み取り時に 0.5〜2.0 に clamp され、境界値ちょうどはそのまま保持される。
    @Test(arguments: [
        (5.0, 2.0),
        (0.1, 0.5),
        (2.0, 2.0),
        (0.5, 0.5),
    ])
    func zoomIsClampedToRangeOnRead(saved: Double, expected: Double) {
        let storage = InMemoryKeyValueStorage()
        let url = URL(fileURLWithPath: "/tmp/diagram.mmd")
        let store = ZoomStore(storage: storage)

        store.setZoom(saved, for: url)

        #expect(store.zoom(for: url) == expected)
    }

    @Test("rename で旧パスの倍率が新パスへ引き継がれ旧キーは消える")
    func migrateZoomMovesValueToNewKey() {
        let storage = InMemoryKeyValueStorage()
        let old = URL(fileURLWithPath: "/tmp/old.mmd")
        let new = URL(fileURLWithPath: "/tmp/new.mmd")
        let store = ZoomStore(storage: storage)
        store.setZoom(1.75, for: old)

        store.migrateZoom(from: old, to: new)

        #expect(store.zoom(for: new) == 1.75)
        // 旧キーは削除され、既定値に戻る
        #expect(store.zoom(for: old) == ZoomStore.defaultZoom)
    }

    @Test("保存値のないファイルの migrate は新パスに影響しない")
    func migrateZoomWithoutSavedValueIsNoop() {
        let storage = InMemoryKeyValueStorage()
        let old = URL(fileURLWithPath: "/tmp/old.mmd")
        let new = URL(fileURLWithPath: "/tmp/new.mmd")
        let store = ZoomStore(storage: storage)
        store.setZoom(1.5, for: new)

        store.migrateZoom(from: old, to: new)

        // 旧パスに保存値がないため、新パスの既存倍率は上書きされない
        #expect(store.zoom(for: new) == 1.5)
    }

    /// 上限の値そのものではなく、上限を超えたときに古い倍率から忘れることを見る(TASK-945.5)。
    @Test("保存件数の上限を超えたら、最後に倍率を変えたのが最も古いファイルから既定値に戻る")
    func oldestZoomIsForgottenBeyondMaximumCount() {
        let store = ZoomStore(storage: InMemoryKeyValueStorage(), maximumCount: 2)
        let first = URL(fileURLWithPath: "/tmp/first.mmd")
        let second = URL(fileURLWithPath: "/tmp/second.md")
        let third = URL(fileURLWithPath: "/tmp/third.md")
        store.setZoom(0.75, for: first)
        store.setZoom(1.5, for: second)

        store.setZoom(2.0, for: third)

        #expect(store.zoom(for: first) == ZoomStore.defaultZoom)
        #expect(store.zoom(for: second) == 1.5)
        #expect(store.zoom(for: third) == 2.0)
    }
}
