import BefoldKit
import Foundation

/// `.git/index` の監視をアプリで 1 つにまとめる(TASK-947.5)。
///
/// 同じリポジトリを N 窓で開いても、index 1 つにつきウォッチャは 1 つ。窓は購読するだけで、
/// 最初の購読でウォッチャを作り、最後の購読を解除したら止める。鍵は index の URL
/// (`GitRepository.indexURL`)なので、linked worktree は worktree ごとの index で別々に見る。
///
/// 変更の通知は購読者全員へ**同じターンで同期に**配る(await を挟まない)。
/// `GitDiffLoader` は同じ変更から出た全窓の要求を 1 ターンのうちに合流させる前提で、
/// 窓ごとのウォッチャから別々の Task で届いていた頃は、この前提が構造上は保証されていなかった
/// (TASK-321 / TASK-346)。
///
/// libgit2 のリポジトリはここで共有しない(`git_repository` はスレッド間で共有できない /
/// TASK-462)。共有するのは監視だけで、リポジトリは今どおり操作ごとに開く。
@MainActor
final class GitIndexWatchHub {
    /// ウォッチャの生成器。既定は実 `FileWatcher`。テストは生成と停止を数える偽物を渡す。
    typealias WatcherFactory = (URL, @escaping @MainActor @Sendable () -> Void) -> FileWatching

    /// 購読 1 つ。**持っている間だけ有効**で、ハブは弱参照でしか持たない。手放せば次の通知で
    /// 外れ、最後の購読が外れたらウォッチャを止める。`cancel()` はその場で外す(2 回呼んでもよい)。
    @MainActor
    final class Subscription {
        fileprivate let key: String
        fileprivate weak var hub: GitIndexWatchHub?

        fileprivate init(key: String, hub: GitIndexWatchHub) {
            self.key = key
            self.hub = hub
        }

        func cancel() {
            hub?.remove(self)
            hub = nil
        }
    }

    /// 購読者 1 人。購読は弱参照で持つ(解除の呼び忘れで監視が残り続けないように)。
    private struct Subscriber {
        weak var subscription: Subscription?
        let onChange: @MainActor @Sendable () -> Void
    }

    /// index 1 つ分の監視。
    private struct Entry {
        let watcher: FileWatching
        var subscribers: [Subscriber]
    }

    private let makeWatcher: WatcherFactory
    private var entries: [String: Entry] = [:]

    /// 既定のウォッチャは `.git` 直下の変化を毎回知らせる。`git reset --soft` のように index を
    /// 変えない操作でも比較の基準は動き、窓は通知のたびに差分を取り直しているため。
    init(makeWatcher: @escaping WatcherFactory = { url, onChange in
        FileWatcher(path: url, notifiesOnEveryFolderEvent: true, onChange: onChange)
    }) {
        self.makeWatcher = makeWatcher
    }

    /// indexURL の変更を購読する。その index の最初の購読ならウォッチャを作る。
    func subscribe(indexURL: URL, onChange: @escaping @MainActor @Sendable () -> Void) -> Subscription {
        let key = indexURL.normalizedPathKey
        let subscription = Subscription(key: key, hub: self)
        if entries[key] == nil {
            let watcher = makeWatcher(indexURL) { [weak self] in self?.notify(key) }
            entries[key] = Entry(watcher: watcher, subscribers: [])
        }
        entries[key]?.subscribers.append(Subscriber(subscription: subscription, onChange: onChange))
        return subscription
    }

    /// 購読者全員へ同期に配る。手放された購読は先に外す(最後なら止めて配らない)。
    /// 配る途中で購読が解除されても崩れないよう、外した後の一覧を写してから配る。
    private func notify(_ key: String) {
        prune(key) { $0.subscription == nil }
        let subscribers = entries[key]?.subscribers ?? []
        for subscriber in subscribers {
            subscriber.onChange()
        }
    }

    /// 購読を外し、最後の購読ならウォッチャを止める。
    private func remove(_ subscription: Subscription) {
        prune(subscription.key) { $0.subscription == nil || $0.subscription === subscription }
    }

    /// 条件に合う購読者を外す。誰も残らなければウォッチャを止めて監視ごと消す。
    private func prune(_ key: String, where shouldRemove: (Subscriber) -> Bool) {
        guard var entry = entries[key] else { return }
        entry.subscribers.removeAll(where: shouldRemove)
        guard entry.subscribers.isEmpty else {
            entries[key] = entry
            return
        }
        entry.watcher.stop()
        entries[key] = nil
    }
}
