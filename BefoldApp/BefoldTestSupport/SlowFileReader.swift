import BefoldCore
import Foundation
import Testing

/// readData を意図的に足止めし、embedLocalImages(withBlockingWork 内)の完了タイミングを
/// テストから制御するためのフェイク。他のメソッドは base にそのまま委譲する。
public struct SlowFileReader: FileReading {
    public let base: InMemoryFileReader
    public let releaseGate: BlockingGate
    public let completed: LockedBox<Bool>
    /// readData へ入った（＝呼び出し元が埋め込みで中断した）ことをテストへ知らせる。
    public var entered: LockedBox<Bool>?

    public init(
        base: InMemoryFileReader, releaseGate: BlockingGate, completed: LockedBox<Bool>,
        entered: LockedBox<Bool>? = nil
    ) {
        self.base = base
        self.releaseGate = releaseGate
        self.completed = completed
        self.entered = entered
    }

    /// `![alt](gated.png)` を含む markdown の画像埋め込みをゲートできるファイル読み出しを作る。
    /// 中断の発生をテストから制御できる経路は画像埋め込みだけ。
    public static func makeGatedImageFileReader(markdownURL: URL) -> InMemoryFileReader {
        let imageURL = markdownURL.deletingLastPathComponent().appendingPathComponent("gated.png")
        let fileReader = InMemoryFileReader(files: [markdownURL.path: "unused"])
        fileReader.setDataFile(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), at: imageURL)
        return fileReader
    }

    public func fileExists(at url: URL) -> Bool {
        base.fileExists(at: url)
    }

    public func isDirectory(at url: URL) -> Bool {
        base.isDirectory(at: url)
    }

    public func isExistingFile(at url: URL) -> Bool {
        base.isExistingFile(at: url)
    }

    public func readString(from url: URL) throws -> String {
        try base.readString(from: url)
    }

    public func isBinary(at url: URL) -> Bool {
        base.isBinary(at: url)
    }

    public func fileSize(at url: URL) -> Int? {
        base.fileSize(at: url)
    }

    public func modificationDate(at url: URL) -> Date? {
        base.modificationDate(at: url)
    }

    public func readData(from url: URL) throws -> Data {
        entered?.set(true)
        // 開けるのはテスト本体（MainActor）で、混雑すると順番が数分遅れる（TASK-672）。
        // 待機に上限は無い。呼び出し側は必ず `defer { gate.open() }` を置くこと。
        releaseGate.waitUntilOpen()
        let data = try base.readData(from: url)
        completed.set(true)
        return data
    }
}
