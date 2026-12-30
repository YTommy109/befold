@testable import befold
import BefoldTestSupport
import Foundation
import Testing

/// 監視対象の親フォルダごと消えたり、退避されたりして、作り直されたときの扱い。
/// 通知は監視キュー上で数え、MainActor の混雑に左右されない形で見る。
@Suite
struct FileWatcherRecreatedFolderTests {
    private static let debounceDelay: TimeInterval = 0.05
    /// フォルダのイベントから通知までの時限(デバウンス)に、配送の余裕を足したもの。
    private static let settlePeriod: Duration = .seconds(debounceDelay + 0.3)

    /// `build/dist/f.md` を監視し、準備の通知が出そろった状態。
    private struct Fixture {
        let tmp: TempDir
        let build: URL
        let dist: URL
        let file: URL
        let watcher: FileWatcher
        let count: LockedBox<Int>
        let renamed: LockedBox<URL?>
    }

    private func makeFixture(
        renameSettleDelay: TimeInterval = 0.05,
        notifiesOnEveryFolderEvent: Bool = false,
        onChange: @escaping @Sendable () -> Void = {}
    ) async throws -> Fixture {
        let tmp = try TempDir()
        let build = tmp.url.appendingPathComponent("build")
        let dist = build.appendingPathComponent("dist")
        let file = dist.appendingPathComponent("f.md")
        try Self.createWithFolders(file)
        let count = LockedBox(0)
        let renamed = LockedBox<URL?>(nil)
        let watcher = FileWatcher(
            path: file,
            debounceDelay: Self.debounceDelay,
            renameSettleDelay: renameSettleDelay,
            notifiesOnEveryFolderEvent: notifiesOnEveryFolderEvent,
            onChangeOnWatcherQueue: {
                count.update { $0 += 1 }
                onChange()
            },
            onRenameOnWatcherQueue: { url in renamed.set(url) }
        )
        let armed = await confirmWatcherArmed(file: file, callbackCount: count)
        // 最初のフォルダのイベントは必ず通知されるので、先に済ませておく。
        try Data().write(to: dist.appendingPathComponent("sibling"))
        await waitUntil { count.get() > armed }
        try await Task.sleep(for: Self.settlePeriod)
        return Fixture(
            tmp: tmp, build: build, dist: dist, file: file, watcher: watcher, count: count, renamed: renamed
        )
    }

    private static func createWithFolders(_ file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data(UUID().uuidString.utf8).write(to: file)
    }

    /// その場での上書きが通知されることを確かめる。上書きはフォルダのイベントを起こさないので、
    /// 今あるファイルを監視できていなければ届かない。再試行は、監視の登録が終わる前の書き込みを救うため。
    private func expectOverwriteIsNotified(_ fixture: Fixture) async throws {
        try await Task.sleep(for: Self.settlePeriod)
        let (count, file) = (fixture.count, fixture.file)
        let baseline = count.get()
        await waitUntilWithRetry(
            action: { try? Data(UUID().uuidString.utf8).write(to: file) },
            until: { count.get() > baseline }
        )
        #expect(count.get() > baseline)
    }

    /// 作り直しが先に処理されるかどうかで経路が変わるので、直す前のコードでも通ることがある。
    @Test("フォルダを消した直後に作り直しても、その後の上書きを通知する", testTimeLimit())
    func notifiesOverwriteAfterImmediateRecreation() async throws {
        let fixture = try await makeFixture()
        defer { fixture.watcher.stop() }
        try FileManager.default.removeItem(at: fixture.dist)
        try Self.createWithFolders(fixture.file)
        try await expectOverwriteIsNotified(fixture)
    }

    @Test("祖先ごと消えた後の作り直しと、その後の上書きを通知する", testTimeLimit())
    func notifiesRecreationWithAncestors() async throws {
        let fixture = try await makeFixture()
        defer { fixture.watcher.stop() }
        try FileManager.default.removeItem(at: fixture.build)
        try await Task.sleep(for: Self.settlePeriod)
        let count = fixture.count
        let baseline = count.get()

        try Self.createWithFolders(fixture.file)
        await waitUntil { count.get() > baseline }
        #expect(count.get() > baseline)
        try await expectOverwriteIsNotified(fixture)
    }

    @Test("フォルダの退避だけでは通知せず、作り直しと、その後の上書きを通知する", testTimeLimit())
    func notifiesRecreationAfterFolderIsMovedAway() async throws {
        let fixture = try await makeFixture()
        defer { fixture.watcher.stop() }
        let count = fixture.count
        let baseline = count.get()
        try FileManager.default.moveItem(at: fixture.dist, to: fixture.build.appendingPathComponent("old"))
        try await Task.sleep(for: Self.settlePeriod)
        #expect(count.get() == baseline)

        try Self.createWithFolders(fixture.file)
        await waitUntil { count.get() > baseline }
        #expect(count.get() > baseline)
        try await expectOverwriteIsNotified(fixture)
    }

    /// 退避されたファイルの監視は生きたままなので、途切れたかどうかだけを見ていると、
    /// 作り直されたファイルへ移れない。
    @Test("退避した後、フォルダ、ファイルの順に作り直しても、それぞれと後の上書きを通知する", testTimeLimit())
    func notifiesFileCreatedAfterFolderIsRecreated() async throws {
        let fixture = try await makeFixture()
        defer { fixture.watcher.stop() }
        let count = fixture.count
        try FileManager.default.moveItem(at: fixture.dist, to: fixture.build.appendingPathComponent("old"))
        try await Task.sleep(for: Self.settlePeriod)

        let beforeFolder = count.get()
        try FileManager.default.createDirectory(at: fixture.dist, withIntermediateDirectories: false)
        await waitUntil { count.get() > beforeFolder }
        #expect(count.get() > beforeFolder)

        try await Task.sleep(for: Self.settlePeriod)
        let beforeFile = count.get()
        try Self.createWithFolders(fixture.file)
        await waitUntil { count.get() > beforeFile }
        #expect(count.get() > beforeFile)
        try await expectOverwriteIsNotified(fixture)
    }

    @Test("フォルダが無い間、祖先の変化では通知しない", testTimeLimit())
    func ignoresAncestorChangesWhileFolderIsMissing() async throws {
        let fixture = try await makeFixture()
        defer { fixture.watcher.stop() }
        let count = fixture.count
        let beforeRemoval = count.get()
        try FileManager.default.removeItem(at: fixture.dist)
        await waitUntil { count.get() > beforeRemoval }
        // 遅れて届く削除の通知を数えないよう、出そろってから基準を取る。
        try await Task.sleep(for: Self.settlePeriod)
        let baseline = count.get()

        try Data().write(to: fixture.build.appendingPathComponent("other"))
        try await Task.sleep(for: Self.settlePeriod)
        #expect(count.get() == baseline)
    }

    @Test("フォルダが無い間に止めたら、作り直しても通知しない", testTimeLimit())
    func stopWhileFolderIsMissingPreventsCallback() async throws {
        let fixture = try await makeFixture()
        try FileManager.default.removeItem(at: fixture.dist)
        try await Task.sleep(for: Self.settlePeriod)
        fixture.watcher.stop()
        let baseline = fixture.count.get()

        try Self.createWithFolders(fixture.file)
        try await Task.sleep(for: Self.settlePeriod)
        #expect(fixture.count.get() == baseline)
    }

    /// 移動先の判定を待つ間に元のフォルダが作り直されても、移動したファイルの監視を手放さない。
    @Test("ファイルを移した直後にフォルダを作り直しても、移動先を通知する", testTimeLimit())
    func notifiesRenameEvenIfFolderIsRecreatedMeanwhile() async throws {
        let fixture = try await makeFixture(renameSettleDelay: 1)
        defer { fixture.watcher.stop() }
        let moved = fixture.build.appendingPathComponent("moved.md")
        try FileManager.default.moveItem(at: fixture.file, to: moved)
        try FileManager.default.removeItem(at: fixture.dist)
        try FileManager.default.createDirectory(at: fixture.dist, withIntermediateDirectories: false)

        let renamed = fixture.renamed
        await waitUntil { renamed.get() != nil }
        #expect(renamed.get()?.path == moved.resolvingSymlinksInPath().path)
    }

    /// 受け手が不在の猶予を数え直せるよう、フォルダの最後の変化も落とさない。
    /// 監視キューを止めている間に消し、中身の削除とフォルダの削除を 1 回のイベントで届かせる。
    @Test("ファイルが無い間に残りのファイルとフォルダが続けて消えたら、もう一度通知する", testTimeLimit())
    func notifiesWhenRemainingFilesAndFolderDisappearTogether() async throws {
        let holdsQueue = LockedBox(false)
        let isHeld = LockedBox(false)
        let gate = BlockingGate()
        let fixture = try await makeFixture(onChange: {
            guard holdsQueue.get() else { return }
            holdsQueue.set(false)
            isHeld.set(true)
            gate.waitUntilOpen()
        })
        defer {
            // stop() は監視キューを待つので、先に開ける。
            gate.open()
            fixture.watcher.stop()
        }
        holdsQueue.set(true)
        try FileManager.default.removeItem(at: fixture.file)
        await waitUntil { isHeld.get() }
        let count = fixture.count
        let baseline = count.get()

        try FileManager.default.removeItem(at: fixture.dist)
        gate.open()
        await waitUntil { count.get() > baseline }
        #expect(count.get() > baseline)
    }

    @Test("毎回通知する設定では、フォルダを作り直した後も、別のファイルの変化を毎回通知する", testTimeLimit())
    func notifiesEverySiblingChangeAfterRecreationWhenRequested() async throws {
        let fixture = try await makeFixture(notifiesOnEveryFolderEvent: true)
        defer { fixture.watcher.stop() }
        try FileManager.default.removeItem(at: fixture.dist)
        try await Task.sleep(for: Self.settlePeriod)
        try Self.createWithFolders(fixture.file)

        let count = fixture.count
        for name in ["first", "second"] {
            // 前の分の通知が届き終わってから次を作る。
            try await Task.sleep(for: Self.settlePeriod)
            let baseline = count.get()
            try Data().write(to: fixture.dist.appendingPathComponent(name))
            await waitUntil { count.get() > baseline }
            #expect(count.get() > baseline)
        }
    }
}
