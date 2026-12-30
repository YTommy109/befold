@testable import befold
import BefoldTestSupport
import Foundation
import Testing

/// 最後の参照が監視キュー上で外れても、`FileWatcher` の解放でプロセスが落ちないこと(TASK-663)。
///
/// init の `queue.async { self... }` は self を強参照で持つ。作ってすぐ手放すと、最後の解放は
/// そのブロックの破棄(監視キュー上)になり、deinit から `queue.sync` していた頃は
/// libdispatch が「自分が持つキューへの dispatch_sync」として trap した
/// (`swift test` が `unexpected signal code 5` で落ちる)。
struct FileWatcherReleaseOnWatcherQueueTests {
    private final class WeakWatcher: @unchecked Sendable {
        weak var value: FileWatcher?
    }

    @Test("作ってすぐ手放した FileWatcher が監視キュー上で解放されても落ちない")
    func releasingRightAfterInitDoesNotTrap() async throws {
        let temp = try TempDir()
        defer { withExtendedLifetime(temp) {} }
        let file = try temp.file(named: "a.md", contents: "x")
        // 1 回では監視開始のブロックが先に終わって呼び出し側で解放されることがあるため、
        // 何度か繰り返して監視キュー上での解放を確実に踏ませる。
        let watchers = (0 ..< 20).map { _ in
            let weak = WeakWatcher()
            weak.value = FileWatcher(path: file, notifiesOnEveryFolderEvent: false, onChangeOnWatcherQueue: {})
            return weak
        }

        await waitUntil { watchers.allSatisfy { $0.value == nil } }
    }

    /// 監視の付け直しは監視キュー上で走るので、手放した側のスレッドで止めると、止めた後に
    /// 新しい監視が残る。フォルダの階層を深くして付け直しを長引かせ、その途中で手放す。
    @Test("監視の付け直しの途中で手放しても、開いたフォルダを閉じる", testTimeLimit())
    func releasingDuringReattachmentClosesFolder() async throws {
        let temp = try TempDir()
        defer { withExtendedLifetime(temp) {} }
        for attempt in 0 ..< 60 {
            let root = temp.url.appendingPathComponent("r\(attempt)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            let top = root.appendingPathComponent("top")
            let missingFolders = Array(repeating: "d", count: 300).joined(separator: "/")
            let file = top.appendingPathComponent(missingFolders).appendingPathComponent("a.md")
            var watcher: FileWatcher? = FileWatcher(
                path: file, notifiesOnEveryFolderEvent: false, onChangeOnWatcherQueue: {}
            )
            await waitUntil { Self.openPaths(under: root).count == 1 }

            // 近い祖先ができると、監視をそちらへ付け直す。
            try FileManager.default.createDirectory(at: top, withIntermediateDirectories: false)
            try await Task.sleep(for: .microseconds(attempt * 50))
            withExtendedLifetime(watcher) {}
            watcher = nil
        }
        await waitUntil { Self.openPaths(under: temp.url).isEmpty }
    }

    /// このプロセスが開いているもののうち、folder 以下にあるもののパス。並列に走る別のテストの
    /// 分を数えないよう、開いている数ではなくパスで見る。
    private static func openPaths(under folder: URL) -> [String] {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let descriptors = (try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd")) ?? []
        return descriptors.compactMap(Int32.init).compactMap { fd in
            guard fcntl(fd, F_GETPATH, &buffer) != -1 else { return nil }
            let path = buffer.withUnsafeBufferPointer { $0.baseAddress.map { String(cString: $0) } } ?? ""
            return (path + "/").contains("/\(folder.lastPathComponent)/") ? path : nil
        }
    }
}
