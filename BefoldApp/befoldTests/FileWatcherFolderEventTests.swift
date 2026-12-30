@testable import befold
import BefoldTestSupport
import Foundation
import Testing

/// 監視対象と同じフォルダで起きた、別のファイルの変化の扱い。
/// 通知は監視キュー上で数え、MainActor の混雑に左右されない形で見る。
@Suite
struct FileWatcherFolderEventTests {
    private static let debounceDelay: TimeInterval = 0.05
    /// フォルダのイベントから通知までの時限(デバウンス)に、配送の余裕を足したもの。
    private static let settlePeriod: Duration = .seconds(debounceDelay + 0.3)

    private func makeWatcher(
        _ file: URL, debounceDelay: TimeInterval = Self.debounceDelay, count: LockedBox<Int>
    ) -> FileWatcher {
        FileWatcher(
            path: file,
            debounceDelay: debounceDelay,
            notifiesOnEveryFolderEvent: false,
            onChangeOnWatcherQueue: { count.update { $0 += 1 } }
        )
    }

    private static func createSibling(in directory: URL) {
        try? Data().write(to: directory.appendingPathComponent(UUID().uuidString))
    }

    /// interval ごとに action を専用キューで繰り返す。戻り値を cancel すると止まる。
    private static func repeating(
        every interval: TimeInterval,
        _ action: @escaping @Sendable () -> Void
    ) -> DispatchSourceTimer {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "test.repeating"))
        timer.schedule(deadline: .now(), repeating: interval)
        timer.setEventHandler(handler: action)
        timer.resume()
        return timer
    }

    @Test("別のファイルの変化では通知しない", testTimeLimit())
    func ignoresSiblingChanges() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "a")
        let watcher = makeWatcher(file, count: count)
        defer { watcher.stop() }
        let armed = await confirmWatcherArmed(file: file, callbackCount: count)
        // 最初のフォルダのイベントは、登録前の変化を救うために必ず通知する。
        Self.createSibling(in: tmp.url)
        await waitUntil { count.get() > armed }
        // 遅れて届く準備の通知を数えないよう、出そろってから基準を取る。
        try await Task.sleep(for: Self.settlePeriod)
        let baseline = count.get()

        for _ in 0 ..< 3 {
            Self.createSibling(in: tmp.url)
        }
        try await Task.sleep(for: Self.settlePeriod)
        #expect(count.get() == baseline)
    }

    /// 作成は通知が届くまで止めない。混雑で作成の間隔が空くと、絞り込みが無くても通りうるが、
    /// 混雑が理由で落ちることは無い。
    @Test("別のファイルの作成が続いていても、更新を通知する", testTimeLimit())
    func notifiesUpdateWhileSiblingsKeepChanging() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "a")
        let watcher = makeWatcher(file, debounceDelay: 0.3, count: count)
        defer { watcher.stop() }
        let armed = await confirmWatcherArmed(file: file, callbackCount: count, quiescePeriod: 0.6)
        let directory = tmp.url
        // 必ず通知する最初のフォルダのイベントを、先に済ませておく。
        Self.createSibling(in: directory)
        await waitUntil { count.get() > armed }
        let baseline = count.get()

        let noise = Self.repeating(every: 0.02) { Self.createSibling(in: directory) }
        defer { noise.cancel() }
        try Data("updated".utf8).write(to: file)
        await waitUntil { count.get() > baseline }
        #expect(count.get() > baseline)
    }

    /// 通知が届くたびに、受け手が不在の猶予を数え直す(数え直しは `ViewerStoreFileGoneTests` が見る)。
    /// 窓が閉じないことの保証ではない。限界は `FolderEventFilter.shouldNotify` の doc を参照。
    @Test("監視対象が存在しない間は、別のファイルの変化でも毎回通知する", testTimeLimit())
    func notifiesEverySiblingChangeWhileFileIsMissing() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "a")
        let watcher = makeWatcher(file, count: count)
        defer { watcher.stop() }
        let armed = await confirmWatcherArmed(file: file, callbackCount: count)
        try FileManager.default.removeItem(at: file)
        await waitUntil { count.get() > armed }

        for _ in 0 ..< 2 {
            // 前の分の通知が届き終わってから次を作る。
            try await Task.sleep(for: Self.settlePeriod)
            let baseline = count.get()
            Self.createSibling(in: tmp.url)
            await waitUntil { count.get() > baseline }
            #expect(count.get() > baseline)
        }
    }

    /// 置き換えの後の上書きはフォルダのイベントを起こさないので、新しいファイルを監視できて
    /// いなければ届かない。再試行は、張り直した監視の登録が終わる前の書き込みを救うため。
    @Test("rename で置き換えられた後の上書きを通知する", testTimeLimit())
    func notifiesOverwriteAfterReplacementByRename() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "a")
        let watcher = makeWatcher(file, count: count)
        defer { watcher.stop() }
        let armed = await confirmWatcherArmed(file: file, callbackCount: count)
        let staged = try tmp.file(named: "staged", contents: "replaced")
        #expect(rename(staged.path, file.path) == 0)
        await waitUntil { count.get() > armed }
        try await Task.sleep(for: Self.settlePeriod)
        let baseline = count.get()

        await waitUntilWithRetry(
            action: { try? Data(UUID().uuidString.utf8).write(to: file) },
            until: { count.get() > baseline }
        )
        #expect(count.get() > baseline)
    }

    @Test("監視の開始後、最初のフォルダのイベントでは必ず通知する", testTimeLimit())
    func notifiesOnFirstFolderEvent() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "a")
        let watcher = makeWatcher(file, count: count)
        defer { watcher.stop() }
        let directory = tmp.url
        await waitUntilWithRetry(action: { Self.createSibling(in: directory) }, until: { count.get() > 0 })
        #expect(count.get() > 0)
    }

    @Test("同じフォルダのシンボリックリンクで開いたとき、リンク先の張り替えを通知する", testTimeLimit())
    func notifiesWhenSymlinkIsRetargeted() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let first = try tmp.file(named: "1.log", contents: "a")
        let second = try tmp.file(named: "2.log", contents: "bb")
        let link = tmp.url.appendingPathComponent("latest.log")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: first)
        let watcher = makeWatcher(link, count: count)
        defer { watcher.stop() }
        let armed = await confirmWatcherArmed(file: first, callbackCount: count)
        Self.createSibling(in: tmp.url)
        await waitUntil { count.get() > armed }
        let baseline = count.get()

        // 一時リンクを rename で被せ、フォルダのイベントを 1 回にする手順(ln -sfn と同じ結果)。
        let staged = tmp.url.appendingPathComponent("staged")
        try FileManager.default.createSymbolicLink(at: staged, withDestinationURL: second)
        #expect(rename(staged.path, link.path) == 0)
        await waitUntil { count.get() > baseline }
        #expect(count.get() > baseline)
    }

    @Test("開けなかったファイルが読めるようになった後、フォルダのイベントで通知する", testTimeLimit())
    func notifiesWhenUnreadableFileBecomesReadable() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "a")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        let watcher = makeWatcher(file, count: count)
        defer { watcher.stop() }
        let directory = tmp.url
        await waitUntilWithRetry(action: { Self.createSibling(in: directory) }, until: { count.get() > 0 })
        try await Task.sleep(for: Self.settlePeriod)
        let baseline = count.get()

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        Self.createSibling(in: directory)
        await waitUntil { count.get() > baseline }
        #expect(count.get() > baseline)
    }

    /// index が変わらない操作(`git reset --soft` など)でも、差分は取り直す必要がある。
    /// 通知を index の変化だけに絞ると、それが止まる。
    @Test("git の監視は、index 以外の .git 直下の変化を毎回配る", testTimeLimit())
    @MainActor
    func gitIndexHubReportsEverySiblingChange() async throws {
        let count = LockedBox(0)
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let index = try tmp.file(named: "index", contents: "a")
        let hub = GitIndexWatchHub()
        defer { withExtendedLifetime(hub) {} }
        let subscription = hub.subscribe(indexURL: index) { count.update { $0 += 1 } }
        defer { subscription.cancel() }
        let directory = tmp.url
        await waitForMainActorDelivery(action: { Self.createSibling(in: directory) }, until: { count.get() > 0 })
        // 1 回目の分の残りが届き終わるのを待つ(製品の既定のデバウンス 0.2 秒 + 余裕)。
        try await Task.sleep(for: .seconds(0.6))
        let baseline = count.get()
        Self.createSibling(in: directory)
        await waitForMainActorDelivery { count.get() > baseline }
        #expect(count.get() > baseline)
    }
}
