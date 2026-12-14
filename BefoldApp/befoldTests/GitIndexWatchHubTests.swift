@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// `.git/index` の監視はアプリで 1 つのハブが持ち、窓は購読する(TASK-947.5)。
@Suite
@MainActor
struct GitIndexWatchHubTests {
    private let mainIndex = URL(fileURLWithPath: "/repo/.git/index")
    /// linked worktree の index。本体の index とは別のファイル。
    private let worktreeIndex = URL(fileURLWithPath: "/repo/.git/worktrees/feature/index")

    /// 作ったウォッチャを記録するハブ。
    private func makeHub() -> (GitIndexWatchHub, LockedBox<[RecordingWatcher]>) {
        let watchers = LockedBox<[RecordingWatcher]>([])
        let hub = GitIndexWatchHub { url, onChange in
            let watcher = RecordingWatcher(path: url, fire: onChange)
            watchers.update { $0.append(watcher) }
            return watcher
        }
        return (hub, watchers)
    }

    @Test("同じ index を何度購読してもウォッチャは 1 つで、最後の購読の解除で止まる")
    func oneWatcherPerIndexUntilLastSubscriptionEnds() throws {
        let (hub, watchers) = makeHub()
        let first = hub.subscribe(indexURL: mainIndex) {}
        let second = hub.subscribe(indexURL: mainIndex) {}
        #expect(watchers.get().count == 1)

        first.cancel()
        let watcher = try #require(watchers.get().first)
        #expect(!watcher.isStopped)

        second.cancel()
        #expect(watcher.isStopped)

        // 止めた後に購読し直せば、新しいウォッチャを張る。
        let third = hub.subscribe(indexURL: mainIndex) {}
        #expect(watchers.get().count == 2)
        third.cancel()
    }

    /// 解除の呼び忘れで監視が残り続けない。購読を手放せば、次の通知で外れて止まる。
    @Test("購読を手放すと、次の通知で外れてウォッチャが止まる")
    func droppedSubscriptionStopsWatcherOnNextChange() throws {
        let (hub, watchers) = makeHub()
        let called = LockedBox(0)
        var subscription: GitIndexWatchHub.Subscription? = hub.subscribe(indexURL: mainIndex) {
            called.update { $0 += 1 }
        }
        withExtendedLifetime(subscription) {}
        subscription = nil
        let watcher = try #require(watchers.get().first)

        watcher.fire()

        #expect(called.get() == 0)
        #expect(watcher.isStopped)
    }

    @Test("解除を 2 回呼んでも、ほかの購読を数え違えない")
    func cancellingTwiceDoesNotDropOthers() throws {
        let (hub, watchers) = makeHub()
        let first = hub.subscribe(indexURL: mainIndex) {}
        let second = hub.subscribe(indexURL: mainIndex) {}
        first.cancel()
        first.cancel()
        #expect(try !#require(watchers.get().first).isStopped)
        withExtendedLifetime(second) {}
    }

    @Test("linked worktree の index は別に監視し、通知が混ざらない")
    func worktreeIndexesAreWatchedSeparately() throws {
        let (hub, watchers) = makeHub()
        let mainCount = LockedBox(0)
        let worktreeCount = LockedBox(0)
        let main = hub.subscribe(indexURL: mainIndex) { mainCount.update { $0 += 1 } }
        let worktree = hub.subscribe(indexURL: worktreeIndex) { worktreeCount.update { $0 += 1 } }
        #expect(watchers.get().count == 2)

        try #require(watchers.get().first { $0.path == worktreeIndex }).fire()

        #expect(mainCount.get() == 0)
        #expect(worktreeCount.get() == 1)
        withExtendedLifetime((main, worktree)) {}
    }

    /// `GitDiffLoader` は同じ変更から出た全窓の要求を 1 ターンで合流させる(TASK-321 / 346)。
    /// 通知を呼んだ直後に await を挟まず数えるので、配る側が Task を挟むと落ちる。
    @Test("1 回の変更を購読者全員へ同じターンで配る")
    func deliversToAllSubscribersInTheSameTurn() throws {
        let (hub, watchers) = makeHub()
        let counts = LockedBox([0, 0, 0])
        let subscriptions = (0 ..< 3).map { index in
            hub.subscribe(indexURL: mainIndex) { counts.update { $0[index] += 1 } }
        }

        try #require(watchers.get().first).fire()

        #expect(counts.get() == [1, 1, 1])
        withExtendedLifetime(subscriptions) {}
    }

    @Test("配っている途中で購読が解除されても、残りの購読者へ配り終える")
    func cancellationDuringDeliveryKeepsDelivering() throws {
        let (hub, watchers) = makeHub()
        let delivered = LockedBox(0)
        let box = LockedBox<GitIndexWatchHub.Subscription?>(nil)
        box.set(hub.subscribe(indexURL: mainIndex) { box.get()?.cancel() })
        let other = hub.subscribe(indexURL: mainIndex) { delivered.update { $0 += 1 } }

        try #require(watchers.get().first).fire()

        #expect(delivered.get() == 1)
        withExtendedLifetime(other) {}
    }

    /// 2 窓が同じリポジトリを開いた形。git 状態の取得で同じ index を知った 2 つのサイドバーが、
    /// 監視を 1 つに相乗りし、閉じたら止まる。
    @Test("2 つのサイドバーが同じ index を購読すると監視は 1 つで、両方閉じると止まる")
    func twoSidebarsShareOneWatch() async throws {
        let (hub, watchers) = makeHub()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("GitIndexWatchHubTests")
        let result = GitStatusResult(
            snapshot: GitStatusSnapshot(statuses: [:], indexURL: mainIndex), repositoryRoot: directory
        )
        let indexPolls = LockedBox(0)
        let git = SidebarGitReadingStub(statuses: { _, policy in
            if policy == .onlyIfIndexChanged { indexPolls.update { $0 += 1 } }
            return result
        })
        let host = SidebarNavigatorStubHost(currentFileURL: directory.appendingPathComponent("a.md"))
        let navigators = (0 ..< 2).map { _ in
            SidebarNavigator(
                currentDirectory: directory, entries: [], selection: nil, home: directory,
                displayDefaults: SidebarDisplayDefaults(storage: InMemoryKeyValueStorage()).binding(),
                directoryLister: { _, _, _ in .empty }, git: git, gitIndexHub: hub
            )
        }
        for navigator in navigators {
            navigator.attach(to: host)
            navigator.refreshGitStatuses(policy: .always)
            await navigator.pendingGitStatusTask?.value
        }
        #expect(watchers.get().count == 1)

        let watcher = try #require(watchers.get().first)
        watcher.fire()
        for navigator in navigators {
            await navigator.pendingGitStatusTask?.value
        }
        #expect(indexPolls.get() == 2)

        navigators[0].cancelPendingListing()
        #expect(!watcher.isStopped)
        navigators[1].cancelPendingListing()
        #expect(watcher.isStopped)
    }

    /// ハブはアプリで 1 個。本体で作るのは窓の生成経路の合成点だけ(窓ごとに作ると監視が窓の数に戻る)。
    @Test("本体で GitIndexWatchHub を作るのは ViewerWindowManagerFactory だけ")
    func hubIsCreatedOnlyByTheFactory() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("befold")
        let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var creators: [String] = []
        var scanned = 0
        for case let url as URL in files where url.pathExtension == "swift" {
            scanned += 1
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: .newlines)
            let creates = lines.contains { line in
                let code = line.trimmingCharacters(in: .whitespaces)
                return !code.hasPrefix("//") && code.contains("GitIndexWatchHub(")
            }
            if creates { creators.append(url.lastPathComponent) }
        }
        #expect(scanned > 100)
        #expect(creators == ["ViewerWindowManagerFactory.swift"])
    }
}
