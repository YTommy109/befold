import BefoldKit
@testable import BefoldRenderKit
import Testing

/// 実 WKWebView の描画面を組み立てたときに、生成時の設定値が窓のライブ値の出発点になること
/// （#813 / TASK-946.1）。読み直しの側は befoldTests の SurfaceSettingsReloadTests が記録用の面で見る。
@MainActor
struct SurfaceSettingsSeedTests {
    @Test("面を構成すると、生成時の値が窓のライブ値の出発点になる")
    func makingSurfaceSeedsLiveSettings() throws {
        let renderer = ViewerRenderer()
        _ = WebKitRenderSurface.make(
            for: renderer, initialZoom: 1.0, findOptionsPreference: nil, codeFontFamily: "Menlo"
        )

        let sources = try #require(renderer.surfaceSettings.userScriptSources())
        #expect(sources.contains(ViewerBridge.monoFontFamilyScript("Menlo")))
    }
}
