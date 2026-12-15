@testable import befold
import BefoldKit
import BefoldPDFProbe
import BefoldTestSupport
import Foundation
import Testing

/// XSL を伴う XML の読み込み経路(TASK-608 / TASK-609)。
/// `ViewerLoadPipelineTests` から分けてあるのは、同居させると
/// `type_body_length` を超えるため(規約どおり型を分割する)。
@Suite
struct ViewerLoadPipelineXMLTests {
    private let chunkedReaderFactory: ViewerLoadPipeline.ChunkedReaderFactory = { cache, fileType in
        try ViewerLoadPipeline.defaultChunkedReaderFactory(cache, fileType)
    }

    private func inputs(
        _ url: URL, _ fileType: FileType, _ fileReader: any FileReading
    ) -> ViewerLoadPipeline.Inputs {
        ViewerLoadPipeline.Inputs(
            resolved: url,
            fileType: fileType,
            fileReader: fileReader,
            chunkedReaderFactory: chunkedReaderFactory,
            isPDFReadable: PDFDataProbe.isReadable
        )
    }

    /// 1000 行(`StringChunkReader.linesPerChunk`)を超える XML。
    /// XSL があれば全量読み込みへ、無ければ従来どおりチャンク読み込みへ落ちる。
    private func longXML() -> String {
        "<?xml version=\"1.0\"?>\n<root>\n"
            + String(repeating: "  <item>x</item>\n", count: 2000)
            + "</root>\n"
    }

    private let stylesheet = """
    <?xml version="1.0"?>
    <xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
      <xsl:template match="/"><div/></xsl:template>
    </xsl:stylesheet>
    """

    @Test("XSL を解決できる XML は 1000 行を超えても全量読み込みになる")
    func xmlWithStylesheetLoadsWhole() async {
        let url = URL(fileURLWithPath: "/tmp/law.xml")
        let xml = longXML()
        let fileReader = InMemoryFileReader(files: [
            url.path: xml,
            "/tmp/law.xsl": stylesheet,
        ])

        let outcome = await ViewerLoadPipeline.load(inputs(url, .xml, fileReader), host: .app)

        guard case let .text(text, _, _) = outcome else {
            Issue.record("text outcome を期待したが \(outcome) だった")
            return
        }
        // 打ち切られていれば末尾の閉じタグが欠ける = XSLT 変換が必ず失敗する。
        #expect(text.hasSuffix("</root>\n"))
    }

    @Test("XSL を解決できない XML は従来どおりチャンク読み込みで段階描画する")
    func xmlWithoutStylesheetStaysChunked() async {
        let url = URL(fileURLWithPath: "/tmp/plain.xml")
        let fileReader = InMemoryFileReader(files: [url.path: longXML()])

        let outcome = await ViewerLoadPipeline.load(inputs(url, .xml, fileReader), host: .app)

        guard case let .chunked(_, _, _, isAtEnd) = outcome else {
            Issue.record("chunked outcome を期待したが \(outcome) だった")
            return
        }
        #expect(!isAtEnd)
    }

    /// 隣に `.xsl` が無くても、法令標準XMLは同梱の XSL(`JapaneseLawStylesheet`)で解決できるので
    /// 全量読み込みになる。`befold --check` もこの経路で判定するため、同梱 XSL がパイプラインと
    /// 別のモジュールへ離れて読めなくなると、ここが chunked に落ちる(TASK-955)。
    @Test("隣に XSL の無い法令標準XMLも、同梱の XSL で全量読み込みになる")
    func japaneseLawXMLLoadsWholeWithBundledStylesheet() async {
        let url = URL(fileURLWithPath: "/tmp/constitution.xml")
        let xml = "<?xml version=\"1.0\"?>\n<Law Era=\"Showa\" Year=\"21\" Num=\"000\">\n"
            + String(repeating: "  <Sentence>x</Sentence>\n", count: 2000)
            + "</Law>\n"
        let fileReader = InMemoryFileReader(files: [url.path: xml])

        let outcome = await ViewerLoadPipeline.load(inputs(url, .xml, fileReader), host: .app)

        guard case let .text(text, _, _) = outcome else {
            Issue.record("text outcome を期待したが \(outcome) だった")
            return
        }
        #expect(text.hasSuffix("</Law>\n"))
    }

    @Test("10MB を超える XML も XSL があれば全量読み込みになる")
    func largeXMLWithStylesheetLoadsWhole() async {
        let url = URL(fileURLWithPath: "/tmp/large-law.xml")
        // 非行指向テキストの上限(10MB)は超えるが XSLT 変換の上限(20MB)には収まる規模。
        let body = String(
            repeating: "  <item>x</item>\n", count: LoadHost.app.sizeLimit(for: .wholeText) / 12
        )
        let fileReader = InMemoryFileReader(files: [
            url.path: "<?xml version=\"1.0\"?>\n<root>\n" + body + "</root>\n",
            "/tmp/large-law.xsl": stylesheet,
        ])

        let outcome = await ViewerLoadPipeline.load(inputs(url, .xml, fileReader), host: .app)

        guard case .text = outcome else {
            Issue.record("text outcome を期待したが \(outcome) だった")
            return
        }
    }

    /// QuickLook は appex のメモリに収めるため、変換表示の上限が全量テキストと同じ 2MB のまま。
    /// 同じ XML でも、本体は全量読み込み(変換表示)、QuickLook はチャンク読み込み(ソース表示)になる。
    @Test("XSLT 変換の上限は本体だけに効き、QuickLook は 2MB を超える XML をチャンクで読む")
    func xmlTransformLimitAppliesToMainAppOnly() async {
        let url = URL(fileURLWithPath: "/tmp/mid-law.xml")
        // 1 行 17 バイト × 上限バイト数 / 16 で、QuickLook の上限をわずかに超える規模にする。
        let body = String(
            repeating: "  <item>x</item>\n", count: LoadHost.quickLook.sizeLimit(for: .xmlTransform) / 16
        )
        let fileReader = InMemoryFileReader(files: [
            url.path: "<?xml version=\"1.0\"?>\n<root>\n" + body + "</root>\n",
            "/tmp/mid-law.xsl": stylesheet,
        ])

        let app = await ViewerLoadPipeline.load(inputs(url, .xml, fileReader), host: .app)
        let quickLook = await ViewerLoadPipeline.load(inputs(url, .xml, fileReader), host: .quickLook)

        guard case .text = app, case .chunked = quickLook else {
            Issue.record("本体は text、QuickLook は chunked を期待したが \(app) / \(quickLook) だった")
            return
        }
    }

    @Test("全量読み込みの上限を超える XML は XSL があってもチャンク読み込みのまま")
    func oversizedXMLWithStylesheetStaysChunked() async {
        let url = URL(fileURLWithPath: "/tmp/huge.xml")
        // 1 行 17 バイト × 上限バイト数 / 16 で、上限をわずかに超える規模にする。
        let body = String(
            repeating: "  <item>x</item>\n", count: LoadHost.app.sizeLimit(for: .xmlTransform) / 16
        )
        let fileReader = InMemoryFileReader(files: [
            url.path: "<?xml version=\"1.0\"?>\n<root>\n" + body + "</root>\n",
            "/tmp/huge.xsl": stylesheet,
        ])

        let outcome = await ViewerLoadPipeline.load(inputs(url, .xml, fileReader), host: .app)

        guard case .chunked = outcome else {
            Issue.record("chunked outcome を期待したが \(outcome) だった")
            return
        }
    }
}
