import BefoldKit
@testable import BefoldRenderKit
import Foundation
import Testing

/// viewer.html を読み直すとき（直接 HTML モードからの復帰）に、注入する設定値が
/// 生成時の値へ戻らないこと（#813 / TASK-946.1）。
@MainActor
struct SurfaceSettingsReloadTests {
    /// 生成時の値で描画面を作ったことにした renderer と、記録するだけの面。
    private func makeRenderer() -> (ViewerRenderer, ViewerRendererMessageStubs.Surface) {
        let renderer = ViewerRenderer()
        renderer.surfaceSettings.settings = renderer.surfaceOptions(
            initialZoom: 1.0, findOptionsPreference: nil
        ).settings
        let surface = ViewerRendererMessageStubs.Surface()
        renderer.surface = surface
        return (renderer, surface)
    }

    @Test("読み直しで注入する user script は、生成後に変えた設定のいまの値を持つ")
    func reloadInjectsCurrentSettings() throws {
        let (renderer, surface) = makeRenderer()

        renderer.surfaceSettings.applyCodeFont(family: "Menlo", points: 15)
        renderer.surfaceSettings.applyCsvNumberFormat(grouping: false, negativeStyle: .triangle)
        renderer.messageRouter.surfaceDidReceiveBridgeMessage(
            name: ViewerBridgeMessage.findOptionsChanged.rawValue,
            body: ["caseSensitive": true, "wholeWord": true, "useRegex": false]
        )
        renderer.messageRouter.surfaceDidReceiveBridgeMessage(
            name: ViewerBridgeMessage.jumpLevelsChanged.rawValue, body: ["levels": ["h2"]]
        )
        renderer.initialPageZoom = 1.5

        renderer.directHTML.exit(surface: surface) {}

        let sources = try #require(surface.userScriptReplacements.last)
        let expected = [
            ViewerBridge.monoFontFamilyScript("Menlo"),
            ViewerBridge.codeFontSizeScript(15),
            ViewerCsvBridge.csvNumberGroupingScript(false),
            ViewerCsvBridge.csvNegativeStyleScript(.triangle),
            ViewerFindBridge.initialFindOptionsScript(
                .init(caseSensitive: true, wholeWord: true, useRegex: false)
            ),
            ViewerJumpBridge.initialJumpLevelsScript(HeadingJumpLevels(levels: [2])),
            ViewerBridge.initialZoomScript(1.5),
        ]
        for script in expected {
            #expect(sources.contains(script), "\(script)")
        }
    }

    @Test("面を構成すると、生成時の値が窓のライブ値の出発点になる")
    func makingSurfaceSeedsLiveSettings() throws {
        let renderer = ViewerRenderer()
        _ = WebKitRenderSurface.make(
            for: renderer, initialZoom: 1.0, findOptionsPreference: nil, codeFontFamily: "Menlo"
        )

        let sources = try #require(renderer.surfaceSettings.userScriptSources())
        #expect(sources.contains(ViewerBridge.monoFontFamilyScript("Menlo")))
    }

    @Test("ライブ値は窓（renderer）ごとで、別の窓の変更は混ざらない")
    func liveSettingsArePerRenderer() throws {
        let (changed, _) = makeRenderer()
        let (untouched, surface) = makeRenderer()

        changed.surfaceSettings.applyCodeFont(family: "Menlo", points: 15)
        untouched.directHTML.exit(surface: surface) {}

        let sources = try #require(surface.userScriptReplacements.last)
        #expect(sources.contains(ViewerBridge.monoFontFamilyScript(nil)))
    }

    @Test("ズームの範囲と刻みは ZoomLimits から注入し、viewer-bundle.js は数値を持たない")
    func zoomLimitsComeFromSwiftOnly() throws {
        let (renderer, _) = makeRenderer()
        let sources = try #require(renderer.surfaceSettings.userScriptSources())
        #expect(sources.contains(ZoomLimits.standard.script))

        let bundle = try ViewerBridgeContractSupport.viewerBundleSource()
        #expect(bundle.contains("window._mmdZoomLimits.step"))
        let literals = try ViewerBridgeContractSupport.matches(
            of: #"(?:var|let|const)\s+ZOOM_(?:MIN|MAX|STEP|DEFAULT)\s*=\s*-?\d"#, in: bundle
        )
        #expect(literals.isEmpty)
    }
}
