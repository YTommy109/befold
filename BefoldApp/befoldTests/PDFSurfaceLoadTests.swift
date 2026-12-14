@testable import befold
import BefoldKit
import BefoldPDFProbe
import BefoldTestSupport
import Foundation
import PDFKit
import Testing

/// PDF を `PDFView` で描くための読み込み経路(TASK-564.1)。
///
/// PDF だけが base64 を経由せず `Data` のまま運ばれる。ここでは
/// 「Data で来ること」「壊れた PDF が拒否理由になること」「表示状態へ
/// そのまま載ること」を固定する。描画そのもの(`PDFView`)は自動テストの対象外。
@Suite
struct PDFSurfaceLoadTests {
    private func makeOutcome(data: Data) async -> ViewerLoadPipeline.Outcome {
        let url = URL(fileURLWithPath: "/files/doc.pdf")
        let reader = InMemoryFileReader()
        reader.setDataFile(data, at: url)
        return await ViewerLoadPipeline.load(
            ViewerLoadPipeline.Inputs(
                resolved: url,
                fileType: .pdf,
                fileReader: reader,
                chunkedReaderFactory: ViewerLoadPipeline.defaultChunkedReaderFactory,
                isPDFReadable: PDFDataProbe.isReadable
            ),
            host: .app
        )
    }

    @Test("PDF は base64 の .image ではなく生データの .pdf で返る")
    func pdfLoadsAsRawBinary() async {
        let data = minimalPDFData()

        let outcome = await makeOutcome(data: data)

        guard case let .pdf(loaded, contentHash) = outcome else {
            Issue.record(".pdf を期待したが \(outcome) だった")
            return
        }
        #expect(loaded == data)
        #expect(contentHash != nil)
    }

    @Test("PDF として開けないデータは damagedDocument で拒否される")
    func damagedPDFIsRejected() async {
        let outcome = await makeOutcome(data: Data("not a pdf".utf8))

        // 読み込み自体は成功しているので、ここで理由を付けないと PDFView が
        // 黙って空白を出すだけになる(バナーも出ない)。
        guard case .rejected(.damagedDocument) = outcome else {
            Issue.record(".rejected(.damagedDocument) を期待したが \(outcome) だった")
            return
        }
    }

    @Test("画像は base64 の .image で返る")
    func imagesStayOnTheBase64Path() async {
        let url = URL(fileURLWithPath: "/files/img.png")
        let reader = InMemoryFileReader()
        reader.setDataFile(Data([0x89, 0x50, 0x4E, 0x47]), at: url)

        let outcome = await ViewerLoadPipeline.load(
            ViewerLoadPipeline.Inputs(
                resolved: url,
                fileType: .image(mimeType: "image/png"),
                fileReader: reader,
                chunkedReaderFactory: ViewerLoadPipeline.defaultChunkedReaderFactory,
                isPDFReadable: PDFDataProbe.isReadable
            ),
            host: .app
        )

        guard case .image = outcome else {
            Issue.record(".image を期待したが \(outcome) だった")
            return
        }
    }

    @Test("画像と PDF はサイズ上限と hash の規則を共有する")
    func bothBinaryPathsShareLimitsAndHash() async {
        let reader = InMemoryFileReader()
        let image = URL(fileURLWithPath: "/files/doc.png")
        let pdf = URL(fileURLWithPath: "/files/doc.pdf")
        let data = minimalPDFData()
        reader.setDataFile(data, at: image)
        reader.setDataFile(data, at: pdf)

        let asImage = await load(image, .image(mimeType: "image/png"), reader)
        let asPDF = await load(pdf, .pdf, reader)
        guard case let .image(base64, imageHash) = asImage, case let .pdf(raw, pdfHash) = asPDF else {
            Issue.record(".image と .pdf を期待したが \(asImage) / \(asPDF) だった")
            return
        }
        #expect(base64 == data.base64EncodedString())
        #expect(raw == data)
        // hash はどちらも base64 化前の生データから取るので一致する。
        #expect(imageHash != nil)
        #expect(imageHash == pdfHash)

        for (url, fileType) in [(image, FileType.image(mimeType: "image/png")), (pdf, .pdf)] {
            reader.setSize(LoadHost.app.sizeLimit(for: .binary) + 1, at: url)
            let oversized = await load(url, fileType, reader)
            guard case .rejected(.fileTooLarge) = oversized else {
                Issue.record("\(fileType) は .rejected(.fileTooLarge) を期待したが \(oversized) だった")
                continue
            }
        }
    }

    private func load(
        _ url: URL, _ fileType: FileType, _ reader: InMemoryFileReader
    ) async -> ViewerLoadPipeline.Outcome {
        await ViewerLoadPipeline.load(
            ViewerLoadPipeline.Inputs(
                resolved: url,
                fileType: fileType,
                fileReader: reader,
                chunkedReaderFactory: ViewerLoadPipeline.defaultChunkedReaderFactory,
                isPDFReadable: PDFDataProbe.isReadable
            ),
            host: .app
        )
    }

    @MainActor
    @Test("読み込んだ PDF の Data が表示状態へそのまま載る")
    func displayStateCarriesTheData() async throws {
        let data = minimalPDFData()
        let outcome = await makeOutcome(data: data)
        let state = try #require(
            ViewerContentState.DisplayState(outcome: outcome, fileType: .pdf)
        )
        let contentState = ViewerContentState()

        #expect(contentState.applyDisplayState(state))

        #expect(contentState.fileType == .pdf)
        #expect(contentState.data == data)
        // PDF は文字列の本文を持たない(描くのは PDFView)。
        #expect(contentState.content.isEmpty)
        #expect(contentState.rejectReason == nil)
    }
}
