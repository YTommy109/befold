import Foundation
import Testing

/// 実ビューを作るテストの置き場を固定する（TASK-948.3）。
///
/// PDFView の Vision 解析は、キャッシュの無い環境で libdispatch のワーカーを使い切り、
/// 同じプロセスの実 WKWebView のロードを止める（TASK-907。実測: 一緒に回すと 5/6 でハング、
/// 分けると 0/6）。CI はテストターゲットごとに別のプロセスで回すので、置き場が守られていれば
/// 両者は出会わない。
///
/// - befoldWebKitTests は befold に依存しないので、PDFView（`ZoomingPDFView`）をそもそも作れない
/// - 逆向きと単体テストへの混入は構造で防げないので、ここでソースを走査して落とす
///
/// 文字列で見るので、補助関数の奥で作る間接の生成は拾えない。置き場を決めたときは、
/// `ViewerWebViewFactory.makeWebView` と `ZoomingPDFView` の初期化に一時的な罠を入れて
/// befoldTests を全件回し、0 回であることを実測した（TASK-948.3 の Notes）。
@Suite
struct RealViewPlacementGuardTests {
    private static let testsRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    private static let appRoot = testsRoot.deletingLastPathComponent()

    /// 実 PDFView を作る式。
    static let pdfViewCreators = ["ZoomingPDFView(", "PDFPreviewView(", " PDFView(", "DocumentSurfaceStack("]
    /// 実 WKWebView にロードさせる式。引数として渡すだけの `WKWebView()` は含めない
    /// （WebContent のプロセスを動かさないので TASK-907 の形にならない）。
    static let webKitLoaders = ["WebKitRenderSurface.make(", "OneShotRenderer(", "loadHTMLString(", "loadFileURL("]

    /// 単体テストに残してよい例外。befold に依存する補助（窓のフィクスチャ）を要るため、
    /// テストターゲットを越えて共有できない。単体のプロセスは実 WebView をロードしないので害は無い。
    private static let unitExceptions: Set = ["PDFRotationLiveValueTests.swift", "RealViewPlacementGuardTests.swift"]

    /// 行コメントを除いた本文に `patterns` のどれかを含むか。
    static func contains(_ patterns: [String], in source: String) -> Bool {
        source.split(separator: "\n").contains { line in
            let code = line.drop { $0 == " " }
            return !code.hasPrefix("//") && patterns.contains { code.contains($0) }
        }
    }

    private static func files(in directory: String, matching patterns: [String]) throws -> [String] {
        let root = appRoot.appendingPathComponent(directory)
        return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .filter { try contains(patterns, in: String(contentsOf: $0, encoding: .utf8)) }
            .map(\.lastPathComponent)
    }

    @Test("単体テストは実 PDFView も実 WebView のロードも作らない")
    func unitTestsCreateNoRealViews() throws {
        let leaked = try Self.files(in: "befoldTests", matching: Self.pdfViewCreators + Self.webKitLoaders)
            .filter { !Self.unitExceptions.contains($0) }
        #expect(leaked.isEmpty, "befoldPDFTests か befoldWebKitTests へ移す: \(leaked)")
    }

    @Test("PDF のテストは実 WebView をロードしない")
    func pdfTestsLoadNoWebView() throws {
        // 探索そのものが壊れて何も見つからない状態を、合格と取り違えない。
        #expect(try !Self.files(in: "befoldPDFTests", matching: Self.pdfViewCreators).isEmpty)
        let leaked = try Self.files(in: "befoldPDFTests", matching: Self.webKitLoaders)
        #expect(leaked.isEmpty, "befoldWebKitTests へ移す: \(leaked)")
    }

    @Test("走査は WebKit のテストに実 WebView のロードを見つける")
    func scanFindsWebKitLoaders() throws {
        #expect(try !Self.files(in: "befoldWebKitTests", matching: Self.webKitLoaders).isEmpty)
    }

    @Test("判定はコメントを除いて生成の式だけを見る")
    func detectionIgnoresComments() {
        #expect(Self.contains(Self.pdfViewCreators, in: "let view = ZoomingPDFView(frame: .zero)"))
        #expect(Self.contains(Self.webKitLoaders, in: "    _ = WebKitRenderSurface.make(for: renderer)"))
        #expect(!Self.contains(Self.pdfViewCreators, in: "// ZoomingPDFView(frame: .zero) を作らない"))
        #expect(!Self.contains(Self.pdfViewCreators, in: "let document = PDFDocument(data: data)"))
        #expect(!Self.contains(Self.webKitLoaders, in: "let placeholder = WKWebView()"))
    }
}
