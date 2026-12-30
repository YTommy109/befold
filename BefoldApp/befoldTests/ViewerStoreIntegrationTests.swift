@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 統合テスト用の短い debounce。プロダクト既定の 0.2s では TSan スローダウン下で
/// 伝搬チェーンが長くなりタイムアウトしやすいため、テストでは短い値を注入して
/// 所要時間とマージンを改善する。ViewerStore の watcherDebounceDelay に渡すと、
/// makeWatcher(WatcherFactory)の第 2 引数として同じ値が渡ってくるため、
/// fastWatcherFactory 側で値を再度ハードコードする必要はない
/// (fileGoneGracePeriod もこの値の 5 倍として連動して短縮される)。
private let testDebounceDelay: TimeInterval = 0.05

/// 実ファイルシステム + 実 FileWatcher で、通知が `@MainActor` の ViewerStore まで
/// 届くことを見る。FileWatcher の検知ロジック自体は FileWatcherIntegrationTests、
/// close で監視が止まることは `ViewerStoreTests.closeStopsWatcher` が見る。
///
/// かつては FileWatcherIntegrationTests と同じ根拠(並列時のイベント配送遅延、
/// docs/dev/flaky-test-filewatcher-investigation.md「追加対策 6」)で直列化していたが、
/// 待機はどれも条件待ちで、直列化を外して 3 回連続で緑を確認した(TASK-662.4)。
@Suite
@MainActor
struct ViewerStoreIntegrationTests {
    /// 実 FileWatcher を短い debounce で生成する watcherFactory。
    /// debounceDelay は ViewerStore から渡された値(watcherDebounceDelay と同一)を
    /// そのまま使う。
    ///
    /// `changeCount` は監視キュー上で数える。監視の登録を、MainActor の混雑に左右されずに
    /// `confirmWatcherArmed` で確かめるため。MainActor へは通常の init と同じ形で渡す
    /// (通常の init そのものは `FileWatcherIntegrationTests.detectsAtomicSave` が通す)。
    /// このスイートはリネームをしないので onRename は渡さずに捨てる(移動は削除として扱われる)。
    private static func fastWatcherFactory(changeCount: LockedBox<Int>) -> DocumentSource.WatcherFactory {
        { url, debounceDelay, onChange, _ in
            FileWatcher(
                path: url,
                debounceDelay: debounceDelay,
                renameSettleDelay: debounceDelay,
                notifiesOnEveryFolderEvent: false,
                onChangeOnWatcherQueue: {
                    changeCount.update { $0 += 1 }
                    Task { @MainActor in onChange() }
                }
            )
        }
    }

    @Test(testTimeLimit())
    func deletingWatchedFileFiresOnFileGone() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "graph TD; A-->B")

        let changeCount = LockedBox(0)
        let store = DocumentSource(
            watcherFactory: Self.fastWatcherFactory(changeCount: changeCount),
            watcherDebounceDelay: testDebounceDelay
        )
        let firedCount = LockedBox(0)
        store.onFileGone = { firedCount.update { $0 += 1 } }
        store.openFile(file, documentID: 1)
        // 読み込みは非同期のため、初回読み込みの完了を待ってから後続の書き換え検知に進む。
        await store.loadTask?.value
        #expect(store.contentState.content == "graph TD; A-->B")
        #expect(firedCount.get() == 0)

        // 削除は一度きり（エッジトリガー）で再実行できず、kevent 登録は resume 後に
        // 非同期完了するため、登録前に削除するとイベントを取りこぼす。登録を確かめてから削除する。
        _ = await confirmWatcherArmed(file: file, callbackCount: changeCount)

        try FileManager.default.removeItem(at: file)

        // 削除から発火までに MainActor の順番を 4 回待つので、壁時計の予算を持たせない
        // (混雑だけで 60 秒の予算を超えうる)。
        await waitForMainActorDelivery { firedCount.get() > 0 }
        #expect(firedCount.get() == 1)

        store.close()
    }

    @Test(testTimeLimit())
    func reflectsFileEditAfterDebounce() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let file = try tmp.file(named: "test.mmd", contents: "graph TD; A-->B")

        let changeCount = LockedBox(0)
        let store = DocumentSource(
            watcherFactory: Self.fastWatcherFactory(changeCount: changeCount),
            watcherDebounceDelay: testDebounceDelay
        )
        store.openFile(file, documentID: 1)
        // 読み込みは非同期のため、完了を待ってから検証する。
        await store.loadTask?.value
        #expect(store.contentState.content == "graph TD; A-->B")

        // 監視の登録を確かめてから 1 回だけ書き、デバウンス後の着地を待つ。
        // 着地を待つ間に書き込みを繰り返してはならない。書き込みのたびに読み込みの世代が進み、
        // MainActor の 1 巡が書き込みの間隔より長いと、結果が着地前に捨てられ続ける。
        _ = await confirmWatcherArmed(file: file, callbackCount: changeCount)
        try "graph TD; X-->Y".write(to: file, atomically: true, encoding: .utf8)
        await waitForDeliveryOnMainActor { store.contentState.content == "graph TD; X-->Y" }
        #expect(store.contentState.content == "graph TD; X-->Y")

        store.close()
    }
}
