import Foundation

/// 1 つのフォルダの中身の変化を監視する。フォルダが消えたり退避されたりしている間は、
/// 存在する一番近い祖先を見て、同じパスにフォルダが戻ったら監視を付け直す。
///
/// 監視中のフォルダより上のフォルダが rename されても、監視中のフォルダにはイベントが届かない。
/// その場合は、元のパスに作り直されても付け直せない。
///
/// すべて `queue` 上で触る。`start` の `onEvent` も `queue` 上で呼ぶ。持ち主は手放すときに
/// `stop()` を `queue` 上で呼ぶこと。別のスレッドで呼ぶと、付け直しと重なったときに、
/// 新しい監視が止まらずに残る。
///
/// `@unchecked Sendable` は、持ち主の deinit から `queue` へ渡すため。状態は `queue` が守る。
final class FolderMonitor: @unchecked Sendable {
    private let queue: DispatchQueue
    private var folder = URL(fileURLWithPath: "/")
    private var onEvent: () -> Void = {}
    private var source: DispatchSourceFileSystemObject?

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    /// 監視を始める。監視中なら、新しいフォルダへ切り替える。
    /// - Parameter onEvent: フォルダの中身が変わったときと、作り直されたフォルダへ監視を
    ///   付け直したときに呼ぶ。祖先の変化では呼ばない。
    func start(folder: URL, onEvent: @escaping () -> Void) {
        stop()
        self.folder = folder
        self.onEvent = onEvent
        attach()
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    /// 今のパスで開けるフォルダが監視中のものと違えば、監視を付け直す。
    /// - Returns: 付け直したら true。
    @discardableResult
    private func attach() -> Bool {
        guard let (fd, isFolder) = openNearestExisting() else { return false }
        if let source, FileIdentity(fd: source.handle) == FileIdentity(fd: fd) {
            close(fd)
            return false
        }
        let isReattachment = source != nil
        source?.cancel()

        let newSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: queue
        )
        newSource.setEventHandler { [weak self] in
            guard let self else { return }
            let flags = newSource.data
            // 中身が変わっただけなら付け直しは要らない。open が遅い場所で毎回開かないよう省く。
            if !isFolder || !flags.isDisjoint(with: [.delete, .rename]) { attach() }
            // 消える直前の中身の変化も、付け直しの結果によらず知らせる。
            if isFolder, flags.contains(.write) { onEvent() }
        }
        // 開いてから登録が終わるまでの変化は届かないので、登録後に確かめ直す。
        newSource.setRegistrationHandler { [weak self] in
            guard let self, !attach(), isFolder, isReattachment else { return }
            onEvent()
        }
        newSource.setCancelHandler { close(fd) }
        newSource.resume()
        source = newSource
        return true
    }

    /// フォルダを開く。開けなければ、開ける一番近い祖先を開く。
    private func openNearestExisting() -> (fd: Int32, isFolder: Bool)? {
        var target = folder
        while true {
            let fd = open(target.path, O_EVTONLY)
            if fd >= 0 { return (fd, target == folder) }
            guard target.path != "/" else { return nil }
            target.deleteLastPathComponent()
        }
    }
}
