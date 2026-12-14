import AppKit
@testable import befold
import BefoldTestSupport
import PDFKit
import Testing

/// 回転操作が窓のライブ値へ追随すること（#742）。
///
/// **実 PDFView を作るが、befoldPDFTests ではなくここに置く例外。** 窓を組み立てる
/// `ViewerWindowControllerFixture` は befold に依存する補助で、テストターゲットどうしは
/// 共有できない（TASK-948.3）。単体テストのプロセスは実 WebView のロードを走らせないので、
/// PDFView の解析がロードを止める TASK-907 の形はここでは起きない。
/// `RealViewPlacementGuardTests` はこのファイルだけを例外として名指しする。
@MainActor
@Suite
struct PDFRotationLiveValueTests {
    /// 面を解放すると PDFKit の遅延レイアウトが解放済みの面を触って落ちるので、
    /// プロセスの終わりまで手放さない（`PDFSurfaceRotationTests` の doc を参照）。
    private static var retained: [ZoomingPDFView] = []

    /// 回した結果は窓のライブ値（`store.pdfRotation`）へ追随する（#742）。再読込は
    /// このライブ値を面へ渡すので、追随しないと開いた時点の角度へ戻る。
    @Test("回転操作の結果は窓のライブ値へ追随し、記憶へは書かない")
    func rotatingFollowsTheLiveValue() async throws {
        // 回せるのは PDF を読み込めた後だけ（`canRotate`）なので、実ファイルで開く。
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let pdf = try tmp.file(named: "doc.pdf", data: minimalPDFData())
        let fixture = ViewerWindowControllerFixture(
            file: pdf, realFileSystem: true, prefix: "PDFSurfaceRotationTests.live"
        )
        let controller = fixture.controller
        defer { controller.close() }
        await waitUntilOnMainActor { controller.store.contentState.data != nil }
        // content ペインはプレースホルダなので、PDF の面は手で繋ぐ（本番は `PDFPreviewView` が繋ぐ）。
        let pdfView = ZoomingPDFView(frame: NSRect(x: 0, y: 0, width: 400, height: 500))
        pdfView.document = PDFDocument(data: minimalPDFData())
        pdfView.layoutSubtreeIfNeeded()
        Self.retained.append(pdfView)
        controller.surfaces.pdf.pdfView = pdfView

        controller.documentPresenter.rotate(byDegrees: 90)

        #expect(pdfView.addedRotation == 90)
        #expect(controller.store.pdfRotation == 90)
        #expect(controller.documentPresenter.presentationMemory.rotation(for: pdf) == 0)
    }
}
