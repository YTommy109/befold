@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

@Suite
@MainActor
struct SessionStoreTests {
    @Test
    func savedURLsIsEmptyInitially() {
        let store = SessionStore(storage: InMemoryKeyValueStorage())

        #expect(store.savedURLs().isEmpty)
    }

    @Test
    func noteOpenedPersistsURLAcrossInstances() {
        let storage = InMemoryKeyValueStorage()
        let url = URL(fileURLWithPath: "/tmp/diagram.mmd")

        SessionStore(storage: storage).noteOpened(url)

        let restored = SessionStore(storage: storage).savedURLs()
        #expect(restored == [url])
    }

    @Test
    func noteOpenedPreservesOrderWithoutDuplicates() {
        let storage = InMemoryKeyValueStorage()
        let first = URL(fileURLWithPath: "/tmp/first.mmd")
        let second = URL(fileURLWithPath: "/tmp/second.md")
        let store = SessionStore(storage: storage)

        store.noteOpened(first)
        store.noteOpened(second)
        store.noteOpened(first)

        #expect(SessionStore(storage: storage).savedURLs() == [first, second])
    }

    @Test
    func noteClosedRemovesURL() {
        let storage = InMemoryKeyValueStorage()
        let first = URL(fileURLWithPath: "/tmp/first.mmd")
        let second = URL(fileURLWithPath: "/tmp/second.md")
        let store = SessionStore(storage: storage)
        store.noteOpened(first)
        store.noteOpened(second)

        store.noteClosed(first)

        #expect(SessionStore(storage: storage).savedURLs() == [second])
    }

    @Test("freeze 後の noteClosed は無視される(アプリ終了時にリストが空にならない)")
    func noteClosedAfterFreezeIsIgnored() {
        let storage = InMemoryKeyValueStorage()
        let url = URL(fileURLWithPath: "/tmp/diagram.mmd")
        let store = SessionStore(storage: storage)
        store.noteOpened(url)

        store.freeze()
        store.noteClosed(url)

        #expect(SessionStore(storage: storage).savedURLs() == [url])
    }

    @Test
    func savedLayoutIsNilInitially() {
        let store = SessionStore(storage: InMemoryKeyValueStorage())

        #expect(store.savedLayout() == nil)
    }

    @Test
    func saveLayoutRoundTripsAcrossInstances() {
        let storage = InMemoryKeyValueStorage()
        let layout = SessionLayout(groups: [
            SessionLayout.TabGroup(paths: ["/tmp/a.mmd", "/tmp/b.md"], selectedPath: "/tmp/b.md"),
            SessionLayout.TabGroup(paths: ["/tmp/c.mmd"], selectedPath: "/tmp/c.mmd"),
        ])

        SessionStore(storage: storage).saveLayout(layout)

        #expect(SessionStore(storage: storage).savedLayout() == layout)
    }

    @Test("壊れた JSON は nil を返しフォールバックに切り替わる")
    func savedLayoutReturnsNilForCorruptData() {
        let storage = InMemoryKeyValueStorage()
        storage.set(Data("not json".utf8), forKey: "SessionLayout")

        #expect(SessionStore(storage: storage).savedLayout() == nil)
    }

    @Test("空のレイアウトは nil 扱いでフォールバックに切り替わる")
    func savedLayoutReturnsNilForEmptyGroups() {
        let storage = InMemoryKeyValueStorage()
        SessionStore(storage: storage).saveLayout(SessionLayout(groups: []))

        #expect(SessionStore(storage: storage).savedLayout() == nil)
    }

    @Test
    func noteActivatedPersistsAcrossInstances() {
        let storage = InMemoryKeyValueStorage()
        let url = URL(fileURLWithPath: "/tmp/active.mmd")

        SessionStore(storage: storage).noteActivated(url, kind: .viewer)

        #expect(SessionStore(storage: storage).savedActivePath() == url.normalizedPathKey)
    }

    /// 種別のゲートはストア側にある(TASK-616)。書き手が 2 つ(キー化と終了処理)あり、
    /// 呼び出し側の `if` では片方だけ落とせてしまうため。
    @Test("復元の対象でない種別の noteActivated は既存のアクティブ記録を上書きしない")
    func noteActivatedIgnoresNonRestorableKind() {
        let storage = InMemoryKeyValueStorage()
        let viewer = URL(fileURLWithPath: "/tmp/viewer.mmd")
        let slide = URL(fileURLWithPath: "/tmp/slide.mmd")
        let store = SessionStore(storage: storage)
        store.noteActivated(viewer, kind: .viewer)

        store.noteActivated(slide, kind: .slide)

        #expect(store.savedActivePath() == viewer.normalizedPathKey)
    }

    @Test("アクティブファイルを閉じたら記録もクリアされる")
    func noteClosedClearsMatchingActivePath() {
        let storage = InMemoryKeyValueStorage()
        let url = URL(fileURLWithPath: "/tmp/active.mmd")
        let store = SessionStore(storage: storage)
        store.noteOpened(url)
        store.noteActivated(url, kind: .viewer)

        store.noteClosed(url)

        #expect(store.savedActivePath() == nil)
    }

    @Test("別ファイルを閉じてもアクティブ記録は残る")
    func noteClosedKeepsUnrelatedActivePath() {
        let storage = InMemoryKeyValueStorage()
        let active = URL(fileURLWithPath: "/tmp/active.mmd")
        let other = URL(fileURLWithPath: "/tmp/other.md")
        let store = SessionStore(storage: storage)
        store.noteOpened(active)
        store.noteOpened(other)
        store.noteActivated(active, kind: .viewer)

        store.noteClosed(other)

        #expect(store.savedActivePath() == active.normalizedPathKey)
    }

    @Test("freeze 後の noteClosed はアクティブ記録もクリアしない")
    func noteClosedAfterFreezeKeepsActivePath() {
        let storage = InMemoryKeyValueStorage()
        let url = URL(fileURLWithPath: "/tmp/active.mmd")
        let store = SessionStore(storage: storage)
        store.noteOpened(url)
        store.noteActivated(url, kind: .viewer)

        store.freeze()
        store.noteClosed(url)

        #expect(store.savedActivePath() == url.normalizedPathKey)
    }

    @Test("freeze 後の noteActivated は無視される(終了処理中のキー変更で確定値が上書きされない)")
    func noteActivatedAfterFreezeIsIgnored() {
        let storage = InMemoryKeyValueStorage()
        let active = URL(fileURLWithPath: "/tmp/active.mmd")
        let other = URL(fileURLWithPath: "/tmp/other.md")
        let store = SessionStore(storage: storage)
        store.noteActivated(active, kind: .viewer)

        store.freeze()
        store.noteActivated(other, kind: .viewer)

        #expect(store.savedActivePath() == active.normalizedPathKey)
    }

    @Test("rename でアクティブ記録が新パスに移る")
    func noteRenamedMigratesActivePath() {
        let storage = InMemoryKeyValueStorage()
        let old = URL(fileURLWithPath: "/tmp/old.mmd")
        let new = URL(fileURLWithPath: "/tmp/new.mmd")
        let store = SessionStore(storage: storage)
        store.noteActivated(old, kind: .viewer)

        store.noteRenamed(from: old, to: new)

        #expect(store.savedActivePath() == new.normalizedPathKey)
    }

    @Test("無関係なアクティブ記録は rename で変わらない")
    func noteRenamedKeepsUnrelatedActivePath() {
        let storage = InMemoryKeyValueStorage()
        let active = URL(fileURLWithPath: "/tmp/active.mmd")
        let old = URL(fileURLWithPath: "/tmp/old.mmd")
        let new = URL(fileURLWithPath: "/tmp/new.mmd")
        let store = SessionStore(storage: storage)
        store.noteActivated(active, kind: .viewer)

        store.noteRenamed(from: old, to: new)

        #expect(store.savedActivePath() == active.normalizedPathKey)
    }

    @Test("rename で保存済みレイアウト内のパスと選択タブが書き換わる")
    func noteRenamedRewritesLayoutPaths() {
        let storage = InMemoryKeyValueStorage()
        let old = URL(fileURLWithPath: "/tmp/old.mmd")
        let new = URL(fileURLWithPath: "/tmp/new.mmd")
        let other = "/tmp/other.md"
        let store = SessionStore(storage: storage)
        store.saveLayout(SessionLayout(groups: [
            SessionLayout.TabGroup(paths: [other, old.normalizedPathKey], selectedPath: old.normalizedPathKey),
        ]))

        store.noteRenamed(from: old, to: new)

        let expected = SessionLayout(groups: [
            SessionLayout.TabGroup(paths: [other, new.normalizedPathKey], selectedPath: new.normalizedPathKey),
        ])
        #expect(store.savedLayout() == expected)
    }
}
