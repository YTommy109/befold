import Foundation

/// ファイルの実体を見分ける値。パスが同じでも、作り直されたファイルやフォルダは別の値になる。
struct FileIdentity: Equatable {
    private let device: dev_t
    private let inode: ino_t

    /// 存在しなければ nil。
    init?(path: String) {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        self.init(info)
    }

    init?(fd: Int32) {
        var info = stat()
        guard fstat(fd, &info) == 0 else { return nil }
        self.init(info)
    }

    private init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
    }
}
