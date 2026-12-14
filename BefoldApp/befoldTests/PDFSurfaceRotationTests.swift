import AppKit
@testable import befold
import BefoldTestSupport
import PDFKit
import QuartzCore
import Testing

/// PDF の回転（TASK-564.5）。
///
/// **作った面はプロセスの終わりまで手放さない。** `PDFPage.rotation` を変えると
/// PDFKit は再レイアウトをメインキューへ積む（`didRotatePageNotification:` の
/// ブロック）。テストが終わって面が解放された後にそれが走ると、解放済みの
/// `PDFDocumentView` を触って落ちる（実測: EXC_BAD_ACCESS at 0x0 /
/// `-[PDFDocumentView layoutDocumentView]`。並列実行で数回に 1 回再現した）。
/// 本番の面は窓と同じ寿命なのでこの順序は起きない。
@MainActor
@Suite
struct PDFSurfaceRotationTests {
    /// 解放を遅らせるためだけの保持箱（上の doc を参照）。
    private static var retained: [ZoomingPDFView] = []
    /// 同上。窓も手放さない。
    private static var retainedWindows: [NSWindow] = []

    /// Letter 縦 2 ページの文書。
    private func makeDocument() -> PDFDocument {
        let document = PDFDocument()
        for index in 0 ..< 2 {
            let data = NSMutableData()
            var box = NSRect(x: 0, y: 0, width: 612, height: 792)
            guard let consumer = CGDataConsumer(data: data),
                  let context = CGContext(consumer: consumer, mediaBox: &box, nil)
            else { continue }
            context.beginPage(mediaBox: &box)
            context.endPage()
            context.closePDF()
            if let page = PDFDocument(data: data as Data)?.page(at: 0) {
                document.insert(page, at: index)
            }
        }
        return document
    }

    private func makeView() -> ZoomingPDFView {
        let pdfView = ZoomingPDFView(frame: .zero)
        pdfView.frame = NSRect(x: 0, y: 0, width: 400, height: 500)
        pdfView.document = makeDocument()
        pdfView.layoutSubtreeIfNeeded()
        Self.retained.append(pdfView)
        return pdfView
    }

    /// 回転は**文書全体**へ効く。ページを送るたびに回し直さずに済ませるための判断
    /// （理由は `PDFSurfaceLayout.rotate(byDegrees:in:)` の doc）。
    @Test("回転は文書のすべてのページへ効く")
    func rotationAppliesToEveryPage() throws {
        let pdfView = makeView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 500),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentView = pdfView
        Self.retainedWindows.append(window)
        pdfView.layoutSubtreeIfNeeded()
        CATransaction.flush()

        pdfView.rotate(byDegrees: 90)

        let document = try #require(pdfView.document)
        for index in 0 ..< document.pageCount {
            #expect(document.page(at: index)?.rotation == 90)
        }
    }

    @Test("回転は 0/90/180/270 を巡り、4 回で元へ戻る")
    func rotationWrapsAroundFourTurns() {
        let pdfView = makeView()

        var seen: [Int] = []
        for _ in 0 ..< 4 {
            pdfView.rotate(byDegrees: 90)
            seen.append(pdfView.addedRotation)
        }

        #expect(seen == [90, 180, 270, 0])
    }

    /// 左回転（-90）も正規化されて 270 になる。負の値のまま記憶すると、
    /// 記憶した値との比較が同じ向きでも一致しなくなる。
    @Test("左回転は 270 として正規化される")
    func counterClockwiseNormalizes() {
        let pdfView = makeView()

        pdfView.rotate(byDegrees: -90)

        #expect(pdfView.addedRotation == 270)
    }

    /// 記憶した向きへ合わせ直す（差分だけ回す）。往復で同じ向きに戻る。
    @Test("記憶した回転角へ合わせ直せる")
    func restoresARememberedRotation() {
        let pdfView = makeView()
        pdfView.rotate(byDegrees: 180)
        let remembered = pdfView.addedRotation

        let reopened = makeView()
        reopened.apply(rotation: remembered)

        #expect(reopened.addedRotation == 180)
    }

    /// ページごとにファイル自身の向き（`/Rotate`）を持つ文書。`dataRepresentation()` で
    /// 書き出して読み直すので、各ページの回転はファイルの属性として届く。
    private func makeDocument(intrinsicRotations: [Int]) throws -> PDFDocument {
        let source = makeDocument()
        for (index, degrees) in intrinsicRotations.enumerated() {
            source.page(at: index)?.rotation = degrees
        }
        let data = try #require(source.dataRepresentation())
        let document = try #require(PDFDocument(data: data))
        // 前提: 読み直した時点でファイルの向きを持っている（持たなければ以下は空振りする）。
        #expect((0 ..< document.pageCount).map { document.page(at: $0)?.rotation } == intrinsicRotations)
        return document
    }

    /// 縦長の枠に `/Rotate 90` を付けた横長ページは、記憶が無ければそのまま横長で出る（#742）。
    /// かつては記憶を最終角度として扱い、既定値 0 へ合わせて縦へ戻していた。
    @Test("ファイル自身の向きは、回転の記憶が無ければそのまま保たれる")
    func keepsTheFilesOwnRotation() throws {
        let pdfView = makeView()

        try pdfView.present(
            document: makeDocument(intrinsicRotations: [90, 90]), rotation: 0, zoom: 1.0, scrollFraction: 0
        )

        #expect(pdfView.document?.page(at: 0)?.rotation == 90)
        #expect(pdfView.addedRotation == 0)
    }

    /// 回転はファイル自身の向きへ**足す**ので、ページごとに向きが違っても差は保たれる。
    /// 先頭ページを基準に全ページを同じ角度へ揃えると、向きの違うページが横倒しになる。
    @Test("ページごとに向きが違う文書を回しても、ページ間の向きの差は保たれる")
    func keepsMixedPageRotationsApart() throws {
        let pdfView = makeView()

        try pdfView.present(
            document: makeDocument(intrinsicRotations: [90, 0]), rotation: 90, zoom: 1.0, scrollFraction: 0
        )

        let document = try #require(pdfView.document)
        #expect(document.page(at: 0)?.rotation == 180)
        #expect(document.page(at: 1)?.rotation == 90)
    }

    /// ファイルの変更で文書を作り直しても、手で回した分は保たれる（#742）。
    /// 再読込は面が覚えている角度（ライブ値へ追随させたもの）を渡して `present` し直す。
    @Test("手で回した後に文書を作り直しても、足した角度が保たれる")
    func keepsTheAddedRotationAcrossReload() throws {
        let pdfView = makeView()
        try pdfView.present(
            document: makeDocument(intrinsicRotations: [90, 90]), rotation: 0, zoom: 1.0, scrollFraction: 0
        )
        pdfView.rotate(byDegrees: 90)

        try pdfView.present(
            document: makeDocument(intrinsicRotations: [90, 90]),
            rotation: pdfView.addedRotation, zoom: 1.0, scrollFraction: 0
        )

        #expect(pdfView.addedRotation == 90)
        #expect(pdfView.document?.page(at: 0)?.rotation == 180)
    }

    /// 回転してもフィットで見ている状態は保たれる（AC #2）。
    ///
    /// **`currentZoom == 1` だけを見てはいけない。** 実測では、回転後
    /// `scaleFactorForSizeToFit` と `scaleFactor` がどちらも古いまま比が 1 に
    /// なり、ページが面からはみ出していても通ってしまった（この検証だけを
    /// 持っていたときに見逃した）。**実際に収まっているか**は
    /// `PDFSurfaceRenderingTests` が面の座標で測る。ここでは
    /// 「倍率の意味が 1.0 のままであること」だけを見る。
    @Test("回転してもフィット倍率のままでいる")
    func rotationKeepsTheFittedZoom() {
        let pdfView = makeView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 500),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentView = pdfView
        Self.retainedWindows.append(window)
        pdfView.layoutSubtreeIfNeeded()
        CATransaction.flush()

        pdfView.rotate(byDegrees: 90)
        pdfView.layoutSubtreeIfNeeded()

        #expect(abs(PDFSurfaceLayout.currentZoom(of: pdfView) - 1) < 0.0001)
    }

    /// 回転オーバーレイの経路。拡大して見ていたなら回転後も同じ倍率のまま、
    /// **同期で**決まる。フィット倍率は `largestPageSize` が `page.rotation` を
    /// 織り込んで同期に出せるので、メインキューを待つ理由が無い（TASK-572 の実測:
    /// 同期で入れた倍率は PDFKit の遅延再レイアウトの後も変わらない）。
    @Test("拡大して見ていても回転後に同じ倍率のまま、同期で決まる")
    func rotationKeepsTheZoomSynchronously() {
        let pdfView = makeView()
        pdfView.apply(zoom: 2.0)

        pdfView.rotate(byDegrees: 90)

        let expected = PDFSurfaceLayout.expectedScaleFactor(of: pdfView, zoom: 2.0)
        #expect(abs(PDFSurfaceLayout.currentZoom(of: pdfView) - 2.0) < 0.0001)
        #expect(abs(pdfView.scaleFactor - expected) < 0.0001)
    }

    /// 回転を記憶したファイルへ切り替える経路（`PDFPreviewView.updateNSView` と同じ順序）。
    ///
    /// **回転が後から倍率を書き戻してはならない。** かつて `rotate` は回転前の倍率を
    /// 捕捉してメインキューで入れ直しており、呼び出し側が続けて入れた `initialZoom` を
    /// **前のファイルの倍率**で上書きしていた
    /// （TASK-572 / 実測: 同期区間の終わりで 1.0 → メインキュー 1 周後に 3.0）。
    @Test("回転を記憶したファイルへ切り替えても initialZoom が後から上書きされない")
    func switchingToRotatedFileKeepsInitialZoom() async {
        let pdfView = makeView()
        // 前のファイルは倍率 3.0 で見ていた。
        pdfView.apply(zoom: 3.0)
        pdfView.layoutSubtreeIfNeeded()

        // 次のファイル: 回転 90 の記憶あり、initialZoom は 1.0。
        pdfView.document = makeDocument()
        pdfView.apply(rotation: 90)
        pdfView.apply(zoom: 1.0)
        pdfView.layoutSubtreeIfNeeded()
        let scaleAfterSwitch = pdfView.scaleFactor
        #expect(abs(pdfView.zoom - 1.0) < 0.0001)

        // メインキューを 1 周させても（`MainQueueDrainTests` の前提）倍率は変わらない。
        await drainMainQueue()
        #expect(abs(pdfView.zoom - 1.0) < 0.0001)
        #expect(abs(pdfView.scaleFactor - scaleAfterSwitch) < 0.0001)
    }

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
        let pdfView = makeView()
        controller.surfaces.pdf.pdfView = pdfView

        controller.documentPresenter.rotate(byDegrees: 90)

        #expect(pdfView.addedRotation == 90)
        #expect(controller.store.pdfRotation == 90)
        #expect(controller.documentPresenter.presentationMemory.rotation(for: pdf) == 0)
    }

    /// 回転の記憶は窓の生存期間だけ（位置・表示モードと同じ寿命）。
    @Test("回転は窓の記憶に乗り、新しい窓へは持ち越さない")
    func rotationLivesOnlyInTheWindowMemory() {
        let memory = WindowPresentationMemory(documents: WindowDocuments())
        let pdf = URL(fileURLWithPath: "/files/doc.pdf")

        memory.setRotation(90, for: pdf)

        #expect(memory.rotation(for: pdf) == 90)
        #expect(WindowPresentationMemory(documents: WindowDocuments()).rotation(for: pdf) == 0)
    }

    /// 文書が無ければ回転は何もしない（切替直後の一瞬）。
    @Test("文書が無ければ回転しても落ちない")
    func rotatingWithoutADocumentIsSafe() {
        let pdfView = ZoomingPDFView(frame: .zero)
        Self.retained.append(pdfView)

        pdfView.rotate(byDegrees: 90)

        #expect(pdfView.addedRotation == 0)
    }

    /// 回転の**補間を残さない**（TASK-576）。
    ///
    /// PDFKit は回転後のレイアウトでページのレイヤーへ position / bounds の
    /// `CAAnimation` を積み、回転前の矩形から回転後の矩形へ約 250ms かけて補間する。
    /// `ZoomingPDFView.rotate(byDegrees:)` はそれを剥がすので、**回した直後の
    /// レイヤー木にアニメーションは 1 つも残らない**。
    ///
    /// 剥がす仕掛け（`CATransaction.flush()` で PDFKit に積ませてから消す）が
    /// 効かなくなると、ここが 0 件でなくなって落ちる。それが唯一の検知手段で、
    /// 見た目の補間そのものはテストから測れない。
    @Test("回転はレイヤーにアニメーションを残さない")
    func rotationLeavesNoLayerAnimations() {
        let pdfView = makeView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 500),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.contentView = pdfView
        Self.retainedWindows.append(window)
        pdfView.layoutSubtreeIfNeeded()
        CATransaction.flush()

        pdfView.rotate(byDegrees: 90)
        // PDFKit は CoreAnimation のコミットに合わせてアニメーションを積む。
        // テストは窓を持たないのでコミットが自然には起きない。ここで走らせないと、
        // 積まれる前に数えることになって**修正が無くても 0 件で通る**（実測）。
        CATransaction.flush()

        var stack = [pdfView.documentView?.layer].compactMap(\.self)
        var animations = 0
        while let layer = stack.popLast() {
            animations += (layer.animationKeys() ?? []).count
            stack += layer.sublayers ?? []
        }
        #expect(animations == 0)
    }
}
