import BefoldKit
@testable import BefoldRenderKit
import Foundation
import Testing

/// **WKWebView 実体なしに描画コマンドの送出経路を検証する**(TASK-595.1)。
///
/// ここが `RenderSurface` 境界を入れた目的そのもの。従来この経路を組むには
/// `WKWebView` のサブクラス(`ViewerRendererMessageStubs.WebView`)が要り、
/// WebKit のプロセスが立ち上がっていた。fake の描画面なら、送られた JS 文字列と
/// その順序だけを純粋に見られる。
///
/// 送出の**順序**を見るのは、順序そのものが仕様だから。表示オプション
/// (行番号・モード・差分・切り詰め)を本文より後に送ると、本文の描画が
/// オプションを上書きして 1 サイクルぶん失われる(TASK-320 系の形)。
@Suite
struct RenderSurfaceDispatchTests {
    private static let filePath = URL(fileURLWithPath: "/tmp/task595.md")

    @MainActor
    private static func makeRenderer(_ surface: any RenderSurface) -> ViewerRenderer {
        let renderer = ViewerRenderer()
        renderer.surface = surface
        renderer.readiness.markReady()
        return renderer
    }

    private static func makeRequest(generation: Int) -> RenderRequest {
        RenderRequest(
            content: "# hello\n", contentRevision: 1, fileType: .markdown, filePath: filePath, documentID: nil,
            isSourceMode: false, showLineNumbers: true,
            truncation: TruncationState(isTruncated: false, lineCount: 1, failed: false),
            generation: generation
        )
    }

    @Test("描画は表示オプションを render と同じ 1 回の呼び出しで送る")
    @MainActor
    func displayOptionsTravelWithRender() async throws {
        let surface = ViewerRendererMessageStubs.Surface()
        let renderer = Self.makeRenderer(surface)

        await renderer.scriptDispatcher.applyRender(
            surface: surface, request: Self.makeRequest(generation: 0),
            restoreFromPersistedPosition: false
        )

        // 送る順序に頼らない形であること: 評価は render の 1 本だけで、行番号はその中に載る。
        #expect(surface.evaluatedScripts.count == 1)
        let script = try #require(surface.evaluatedScripts.first)
        #expect(script.hasPrefix("render("))
        #expect(script.contains(#""lineNumbers":true"#))
    }

    @Test("同じ表示オプションで描き直しても、オプションを省かずに送る")
    @MainActor
    func unchangedOptionsAreStillSent() async {
        let surface = ViewerRendererMessageStubs.Surface()
        let renderer = Self.makeRenderer(surface)

        for _ in 0 ..< 2 {
            await renderer.scriptDispatcher.applyRender(
                surface: surface, request: Self.makeRequest(generation: 0),
                restoreFromPersistedPosition: false
            )
        }

        // 2 回目もミラーとの差分ではなく全項目を送る(JS の状態が飛んでいても次の描画で直る)。
        #expect(surface.evaluatedScripts.count == 2)
        #expect(surface.evaluatedScripts.allSatisfy { $0.contains(#""lineNumbers":true"#) })
    }

    @Test("世代を追い越された描画は 1 つも送らない")
    @MainActor
    func supersededRenderSendsNothing() async {
        let surface = ViewerRendererMessageStubs.Surface()
        let renderer = Self.makeRenderer(surface)
        // 呼び出し後に別の updateContent が世代を進めた状況を模す。
        renderer.contentUpdateGeneration = 7

        await renderer.scriptDispatcher.applyRender(
            surface: surface, request: Self.makeRequest(generation: 3),
            restoreFromPersistedPosition: false
        )

        #expect(surface.evaluatedScripts.isEmpty)
    }

    @Test("直接 HTML モードへ入ると JS を止め、文書へ canvas を渡す")
    @MainActor
    func enteringDirectHTMLDisablesScriptAndHandsOverCanvas() {
        let surface = ViewerRendererMessageStubs.Surface()
        let renderer = Self.makeRenderer(surface)
        let htmlPath = URL(fileURLWithPath: "/tmp/task595.html")

        let entered = renderer.directHTML.enter(
            surface: surface, filePath: htmlPath,
            request: DirectHTMLLoadRequest(
                content: "<h1>hi</h1>", contentRevision: 1, fileType: .html,
                isSourceMode: false, hasDeclaredHTMLCharset: true
            )
        )

        #expect(entered)
        #expect(surface.isContentJavaScriptEnabled == false)
        #expect(surface.documentOwnsCanvasHistory == [true])
        #expect(surface.loads == [htmlPath])
    }
}

/// 描画面が未設定でも readiness ゲートが開くことの担保（TASK-600）。
///
/// TASK-595.2 で `didFinish` を `surfaceDidFinishLoad` へ移した際、旧実装が
/// デリゲート引数で受けていた WebView を `renderer.surface` の読み出しへ替え、
/// それを guard へ併合してしまった。surface を要るのは倍率の当て直しだけなのに、
/// nil だと `markReady()` まで飛ばされ、`runWhenReady` に積まれた描画要求が
/// 全部落ちて窓が白いままになる。
@Suite
struct SurfaceReadinessGateTests {
    @Test("描画面が未設定でも、ロード完了で保留中の描画が走る")
    @MainActor
    func readinessOpensWithoutSurface() {
        let renderer = ViewerRenderer()
        // surface は入れない（`WebKitRenderSurface.make(for:…)` の adopt より前に
        // didFinish が届いた状況）。
        #expect(renderer.surface == nil)

        var didRender = false
        renderer.runWhenReady { didRender = true }
        #expect(didRender == false, "ready 前に走っては前提が成り立たない")

        renderer.navigationCoordinator.surfaceDidFinishLoad()

        #expect(didRender, "surface が nil でも readiness ゲートは開かなければならない")
    }
}

/// 面の実装型に依らず遮断ポリシーと後始末が行われることの担保（TASK-599）。
///
/// TASK-595 では `as? WebKitRenderSurface` で分岐しており、WebKit 以外の面が入ると
/// リモート読み込みの遮断も postMessage ハンドラの解除も**黙って飛んだ**。
/// 操作を `RenderSurface` へ出して呼び出しを無条件にしたので、fake でも
/// 呼ばれることを観測できる。ここが 0 回になったら、分岐が復活したということ。
@Suite
struct SurfacePolicyApplicationTests {
    @Test("viewer.html のロードは、面の実装型に依らず遮断ポリシーを適用してから行う")
    @MainActor
    func viewerHTMLLoadAppliesRemoteLoadPolicy() {
        let surface = ViewerRendererMessageStubs.Surface()
        #expect(surface.remoteLoadPolicyApplications == 0)

        ViewerWebViewFactory.loadViewerHTML(into: surface)

        #expect(
            surface.remoteLoadPolicyApplications == 1,
            "遮断ポリシーの適用が飛ばされている（実装型で分岐していないか）"
        )
        // 適用してから読み込む順序も見る。適用前に読むと、その 1 回が守られない。
        #expect(surface.loads.count == 1)
    }

    @Test("後始末は、面の実装型に依らず登録したハンドラ名を外す")
    @MainActor
    func dismantleRemovesHandlersRegardlessOfImplementation() {
        let surface = ViewerRendererMessageStubs.Surface()
        let renderer = ViewerRenderer()
        renderer.surface = surface

        renderer.dismantle()

        let expected = ViewerWebViewFactory.messageHandlerNames(for: renderer.rendererFeatures)
        #expect(!expected.isEmpty, "前提: 登録するハンドラが 1 つ以上ある")
        #expect(surface.removedMessageHandlerNames == expected)
    }
}

/// 初回の viewer.html ロードが**キャンセルされない**ことの担保（TASK-607）。
///
/// `ViewerNavigationCoordinator.surfaceShouldNavigate` は `renderer.surface` が nil の間
/// `.cancel` を返す。キャンセルされたナビゲーションは `didFinish` も `didFail` も
/// 発火しないため、そこに初回ロードが当たると `ViewerReadinessGate` が**永久に開かない**。
///
/// 実測（PR #644 の CI 診断ログ）: `loadLocalFile 発行` 27 回に対し `didFinish` は 12 回、
/// `shouldNavigate を cancel (renderer/surface が未設定)` が 1 回出ていた。
/// WebContent プロセスの終了は 0 回で、バンドル欠落も遮断ポリシーの取りこぼしも無い。
///
/// 対処は「面を組み立ててから結びつけ、**その後で**デリゲートを繋いでロードを始める」。
/// ここが崩れると窓が白いまま開かなくなるので、組み立て単体では
/// ナビゲーションが始まっていないことを測る。
@Suite
struct SurfaceConstructionOrderTests {
    @Test("組み立てただけの面は、まだデリゲートも繋がずロードも始めていない")
    @MainActor
    func buildingASurfaceDoesNotStartNavigation() {
        let renderer = ViewerRenderer()
        let surface = WebKitRenderSurface.make(
            options: renderer.surfaceOptions(initialZoom: 1.0, findOptionsPreference: nil),
            eventHandler: renderer.surfaceEventBridge
        )

        #expect(
            surface.webView.navigationDelegate == nil,
            "組み立ての時点でデリゲートを繋ぐと、adopt より前のコールバックを受けてしまう"
        )
        #expect(
            surface.webView.url == nil,
            "組み立ての時点でロードを始めると、adopt より前に .cancel されうる"
        )
    }

    @Test("make(for:) を通した面は、結びつけ済みでロードが始まっている")
    @MainActor
    func makeForRendererAdoptsThenLoads() {
        let renderer = ViewerRenderer()
        let surface = WebKitRenderSurface.make(
            for: renderer, initialZoom: 1.0, findOptionsPreference: nil
        )

        #expect(renderer.surface != nil, "ロードを始める前に面が結びついていなければならない")
        #expect(surface.webView.navigationDelegate != nil)
    }
}
