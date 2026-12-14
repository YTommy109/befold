import BefoldKit
import BefoldPDFProbe
import BefoldTestSupport
import Foundation
import Testing

/// 画像の読み込み経路(旧 `ContentLoaderTests` から移したもの)。上限・hash の規則を PDF と
/// 共有することは `PDFSurfaceLoadTests` が見る。
@Suite
struct ViewerLoadPipelineBinaryTests {
    private let png = FileType.image(mimeType: "image/png")

    private func load(
        _ url: URL, _ reader: InMemoryFileReader, host: LoadHost = .app
    ) async -> ViewerLoadPipeline.Outcome {
        await ViewerLoadPipeline.load(
            ViewerLoadPipeline.Inputs(
                resolved: url,
                fileType: png,
                fileReader: reader,
                chunkedReaderFactory: ViewerLoadPipeline.defaultChunkedReaderFactory,
                isPDFReadable: PDFDataProbe.isReadable
            ),
            host: host
        )
    }

    @Test("読み込みに失敗した画像は unsupportedFormat で拒否される")
    func readFailureIsRejected() async {
        let reader = InMemoryFileReader()
        let file = URL(fileURLWithPath: "/files/bin.png")
        reader.setFile("data", at: file)
        reader.setReadError(true, at: file)

        let outcome = await load(file, reader)

        guard case .rejected(.unsupportedFormat) = outcome else {
            Issue.record(".rejected(.unsupportedFormat) を期待したが \(outcome) だった")
            return
        }
    }

    @Test("同じ内容には同じ hash、内容が変われば違う hash が付く")
    func contentHashTracksData() async {
        let reader = InMemoryFileReader()
        let same = URL(fileURLWithPath: "/files/same.png")
        let other = URL(fileURLWithPath: "/files/other.png")
        reader.setDataFile(Data([0x89, 0x50, 0x4E, 0x47]), at: same)
        reader.setDataFile(Data([0x89, 0x50, 0x4E, 0x48]), at: other)

        var hashes: [Int?] = []
        for url in [same, same, other] {
            guard case let .image(_, contentHash) = await load(url, reader) else {
                Issue.record("\(url.lastPathComponent) は .image を期待した")
                return
            }
            hashes.append(contentHash)
        }

        #expect(hashes[0] != nil)
        #expect(hashes[0] == hashes[1])
        #expect(hashes[0] != hashes[2])
    }

    @Test("--check は画像の hash を計算しない(判定に使わないため)")
    func checkHostSkipsHash() async {
        let reader = InMemoryFileReader()
        let file = URL(fileURLWithPath: "/files/img.png")
        reader.setDataFile(Data([0x89, 0x50, 0x4E, 0x47]), at: file)

        let outcome = await load(file, reader, host: .check)

        guard case let .image(_, contentHash) = outcome else {
            Issue.record(".image を期待したが \(outcome) だった")
            return
        }
        #expect(contentHash == nil)
    }
}
