@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// pruneMissing が「変更が無ければ書き込まない」ことを検証するための、
/// 書き込み回数を数える設定の置き場。
private final class WriteCountingStorage: KeyValueStorage, @unchecked Sendable {
    private let base = InMemoryKeyValueStorage()
    private let lock = NSLock()
    private var count = 0
    var writeCount: Int {
        lock.withLock { count }
    }

    func object(forKey key: String) -> Any? {
        base.object(forKey: key)
    }

    func set(_ value: Any?, forKey key: String) {
        lock.withLock { count += 1 }
        base.set(value, forKey: key)
    }

    func removeObject(forKey key: String) {
        base.removeObject(forKey: key)
    }
}

@Suite
@MainActor
struct RecentRepositoriesStoreTests {
    private let storage = InMemoryKeyValueStorage()

    private func makeStore(maximumCount: Int = 10) -> RecentRepositoriesStore {
        RecentRepositoriesStore(storage: storage, maximumCount: maximumCount)
    }

    private func url(_ name: String) -> URL {
        URL(fileURLWithPath: "/Users/test/\(name)")
    }

    @Test("初期状態では一覧は空")
    func startsEmpty() {
        #expect(makeStore().entries().isEmpty)
    }

    @Test("記録した順の逆(新しい順)で並ぶ")
    func recordOrdersMostRecentFirst() {
        let store = makeStore()

        store.record(root: url("repoA"), label: "repoA")
        store.record(root: url("repoB"), label: "repoB")

        #expect(store.entries().map(\.label) == ["repoB", "repoA"])
    }

    @Test("既存エントリを開き直すと先頭に移動し重複しない")
    func recordMovesExistingEntryToFront() {
        let store = makeStore()

        store.record(root: url("repoA"), label: "repoA")
        store.record(root: url("repoB"), label: "repoB")
        store.record(root: url("repoA"), label: "repoA")

        #expect(store.entries().map(\.label) == ["repoA", "repoB"])
    }

    @Test("上限を超えた分は古い方から捨てられる")
    func recordDropsOldestBeyondMaximumCount() {
        let store = makeStore(maximumCount: 2)

        store.record(root: url("repoA"), label: "repoA")
        store.record(root: url("repoB"), label: "repoB")
        store.record(root: url("repoC"), label: "repoC")

        #expect(store.entries().map(\.label) == ["repoC", "repoB"])
    }

    @Test("record は既存エントリの lastTabGroup を保持する")
    func recordPreservesExistingLastTabGroup() {
        let store = makeStore()
        store.record(root: url("repoA"), label: "repoA")
        let group = SessionLayout.TabGroup(paths: [url("repoA/a.md").path], selectedPath: url("repoA/a.md").path)
        store.updateLastTabGroup(root: url("repoA"), group)

        store.record(root: url("repoA"), label: "repoA")

        #expect(store.entries().first?.lastTabGroup == group)
    }

    @Test("record は渡された mainRoot を保存する")
    func recordStoresMainRoot() {
        let store = makeStore()

        store.record(root: url("repoA-wt"), label: "repoA-wt", mainRoot: url("repoA"))

        #expect(store.entries().first?.mainRootPath == url("repoA").normalizedPathKey)
    }

    @Test("record は mainRoot 未指定なら既存の mainRootPath を保持する")
    func recordPreservesExistingMainRootWhenNotGiven() {
        let store = makeStore()
        store.record(root: url("repoA-wt"), label: "repoA-wt", mainRoot: url("repoA"))

        store.record(root: url("repoA-wt"), label: "repoA-wt")

        #expect(store.entries().first?.mainRootPath == url("repoA").normalizedPathKey)
    }

    @Test("record は新しい mainRoot が渡されたら既存値を更新する")
    func recordUpdatesMainRootWhenGiven() {
        let store = makeStore()
        store.record(root: url("repoA-wt"), label: "repoA-wt", mainRoot: url("repoA"))

        store.record(root: url("repoA-wt"), label: "repoA-wt", mainRoot: url("repoZ"))

        #expect(store.entries().first?.mainRootPath == url("repoZ").normalizedPathKey)
    }

    @Test("mainRootPath を持たない旧データもデコードでき nil になる")
    func decodesLegacyEntryWithoutMainRootPath() {
        let legacy = Data(#"[{"rootPath":"/Users/test/repoA","label":"repoA"}]"#.utf8)
        storage.set(legacy, forKey: "RecentRepositories")

        let entries = makeStore().entries()

        #expect(entries.map(\.label) == ["repoA"])
        #expect(entries.first?.mainRootPath == nil)
    }

    @Test("groupKey は mainRootPath があればそれを、無ければ rootPath を正規化して返す")
    func groupKeyFallsBackToRootPath() {
        let grouped = RecentRepositoryEntry(
            rootPath: "/Users/test/repoA-wt", label: "wt", lastTabGroup: nil,
            mainRootPath: "/Users/test/repoA"
        )
        let standalone = RecentRepositoryEntry(
            rootPath: "/Users/test/repoA", label: "repoA", lastTabGroup: nil, mainRootPath: nil
        )

        #expect(grouped.groupKey == url("repoA").normalizedPathKey)
        #expect(standalone.groupKey == url("repoA").normalizedPathKey)
    }

    @Test("updateLastTabGroup は該当エントリのタブ構成のみ更新し並び順は変えない")
    func updateLastTabGroupUpdatesWithoutReordering() {
        let store = makeStore()
        store.record(root: url("repoA"), label: "repoA")
        store.record(root: url("repoB"), label: "repoB")
        let group = SessionLayout.TabGroup(paths: [url("repoA/a.md").path], selectedPath: url("repoA/a.md").path)

        store.updateLastTabGroup(root: url("repoA"), group)

        #expect(store.entries().map(\.label) == ["repoB", "repoA"])
        #expect(store.entries().first { $0.label == "repoA" }?.lastTabGroup == group)
    }

    /// 「repoA に paths のタブ構成が保存されている」状態を作る。
    private func makeStoreWithTabGroup(paths: [String]) -> RecentRepositoriesStore {
        let store = makeStore()
        store.record(root: url("repoA"), label: "repoA")
        store.updateLastTabGroup(
            root: url("repoA"), SessionLayout.TabGroup(paths: paths, selectedPath: paths.first)
        )
        return store
    }

    @Test("保存済みタブ構成の真部分集合への縮小は拒否する")
    func updateLastTabGroupRefusesStrictSubset() {
        let store = makeStoreWithTabGroup(paths: ["/a", "/b"])

        store.updateLastTabGroup(root: url("repoA"), SessionLayout.TabGroup(paths: ["/b"], selectedPath: "/b"))

        #expect(store.entries().first?.lastTabGroup?.paths == ["/a", "/b"])
    }

    @Test("同じパス集合なら選択タブの変更が書き込まれる")
    func updateLastTabGroupWritesWhenPathsAreUnchanged() {
        let store = makeStoreWithTabGroup(paths: ["/a", "/b"])

        store.updateLastTabGroup(
            root: url("repoA"), SessionLayout.TabGroup(paths: ["/a", "/b"], selectedPath: "/b")
        )

        #expect(store.entries().first?.lastTabGroup?.selectedPath == "/b")
    }

    @Test("新しいパスを含むタブ構成は書き込まれる")
    func updateLastTabGroupWritesWhenPathsAreAdded() {
        let store = makeStoreWithTabGroup(paths: ["/a", "/b"])

        store.updateLastTabGroup(
            root: url("repoA"), SessionLayout.TabGroup(paths: ["/b", "/c"], selectedPath: "/c")
        )

        #expect(store.entries().first?.lastTabGroup?.paths == ["/b", "/c"])
    }

    @Test("force 付きなら真部分集合でも書き込まれる")
    func updateLastTabGroupForceOverridesRefusal() {
        let store = makeStoreWithTabGroup(paths: ["/a", "/b"])

        store.updateLastTabGroup(
            root: url("repoA"), SessionLayout.TabGroup(paths: ["/b"], selectedPath: "/b"), force: true
        )

        #expect(store.entries().first?.lastTabGroup?.paths == ["/b"])
    }

    @Test("記録されていないルートへの updateLastTabGroup は何もしない")
    func updateLastTabGroupIgnoresUnknownRoot() {
        let store = makeStore()
        let group = SessionLayout.TabGroup(paths: ["/x"], selectedPath: "/x")

        store.updateLastTabGroup(root: url("unknown"), group)

        #expect(store.entries().isEmpty)
    }

    @Test("clear で一覧が全て消える")
    func clearRemovesAllEntries() {
        let store = makeStore()
        store.record(root: url("repoA"), label: "repoA")

        store.clear()

        #expect(store.entries().isEmpty)
    }

    @Test("別インスタンス(再起動相当)でも一覧が読める")
    func entriesPersistAcrossStoreInstances() {
        makeStore().record(root: url("repoA"), label: "repoA")

        let relaunched = makeStore()

        #expect(relaunched.entries().map(\.label) == ["repoA"])
    }

    /// pruneMissing が見るのは fileReader.isDirectory だけなので、実ファイルシステムは
    /// 検証価値を持たない。存在するディレクトリだけを持つインメモリ実装で置き換える。
    private func makeStore(
        storage: (any KeyValueStorage)? = nil, existingDirectories: [URL]
    ) -> RecentRepositoriesStore {
        RecentRepositoriesStore(
            storage: storage ?? self.storage,
            fileReader: InMemoryFileReader(
                directories: Set(existingDirectories.map(\.normalizedPathKey))
            )
        )
    }

    @Test("pruneMissingAsync は存在しないルートを取り除く")
    func pruneMissingRemovesNonExistentRoots() async {
        let present = url("present")
        let missing = url("present/gone")
        let store = makeStore(existingDirectories: [present])
        store.record(root: present, label: "kept")
        store.record(root: missing, label: "gone")

        await store.pruneMissingAsync()

        #expect(store.entries().map(\.label) == ["kept"])
    }

    @Test("pruneMissingAsync はデコード不能な保存データを空リストで上書きしない")
    func pruneMissingLeavesCorruptedDataUntouched() async {
        let store = makeStore()
        let corrupted = Data("not valid json".utf8)
        storage.set(corrupted, forKey: "RecentRepositories")

        await store.pruneMissingAsync()

        #expect((storage.object(forKey: "RecentRepositories") as? Data) == corrupted)
    }

    @Test("pruneMissingAsync は取り除く対象が無ければ storage へ書き込まない")
    func pruneMissingSkipsWriteWhenNothingIsMissing() async {
        let present = url("present")
        let spyDefaults = WriteCountingStorage()
        let store = makeStore(storage: spyDefaults, existingDirectories: [present])
        store.record(root: present, label: "kept")
        let writesAfterRecord = spyDefaults.writeCount

        await store.pruneMissingAsync()

        #expect(spyDefaults.writeCount == writesAfterRecord)
    }
}
