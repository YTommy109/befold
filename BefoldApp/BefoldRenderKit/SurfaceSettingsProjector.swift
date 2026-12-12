import BefoldKit

/// 窓ごとに変わりうる描画面設定（読み直しのたびに注入し直す値）。
struct SurfaceSettings {
    /// 検索バー 3 トグル。生成時は保存値、以後は JS から届く窓のライブ値。
    var findOptions: ViewerFindBridge.FindOptions
    /// 見出しジャンプで目印にするレベル。生成時は保存値（次に開く窓の出発点）、以後は窓のライブ値。
    var headingJumpLevels: HeadingJumpLevels
    /// ソースビュー等幅フォントファミリー名。nil はシステム既定。
    var codeFontFamily: String?
    /// ソースビューのコードフォントサイズ(pt)。nil は未カスタマイズで、
    /// CSS 側の calc(本文*0.75) フォールバックへ委ねてアクセシビリティ文字サイズに追従する。
    var codeFontSizePoints: Double?
    /// CSV/TSV の数値列に桁区切りを入れるか。設定を持たないホスト(QuickLook 等)は
    /// 既定の true でよい(JS 側の既定と同じ意味)。
    var csvGrouping: Bool
    /// CSV/TSV の負の数の表記。設定を持たないホストは既定の .plain でよい。
    var csvNegativeStyle: CsvNegativeStyle
}

/// この窓の描画面設定（コードフォント・CSV の数値表示・検索トグル・見出しレベル）の
/// ライブ値を持ち、viewer.js へ投影する。
///
/// 値は生成時に WKUserScript として注入するが、それだけでは viewer.html を読み直したとき
/// （直接 HTML モードからの復帰）に**生成時の値**が再注入され、その後の変更が失われる
/// （#813）。読み直しのたびに `userScriptSources()` でその時点の値から作り直す。
///
/// 値は窓ごとのライブ値で、保存値（次に開く窓の出発点）は読み直さない（ADR 0002「窓の状態」）。
/// 検索トグルと見出しレベルは JS が持ち主で、変更のたびに postMessage で届く値を写す。
///
/// renderer はこの型を所有するため、寿命は必ず renderer が長い(unowned)。
@MainActor
public final class SurfaceSettingsProjector {
    private unowned let renderer: ViewerRenderer

    /// 面を結びつけるとき（`WebKitRenderSurface.make(for:…)`）に生成時の値が入り、
    /// 以後は窓のライブ値で更新される。面を作る前は nil。
    var settings: SurfaceSettings?

    init(renderer: ViewerRenderer) {
        self.renderer = renderer
    }

    /// コードフォントを変え、viewer.js へ反映する。
    public func applyCodeFont(family: String?, points: Double?) {
        settings?.codeFontFamily = family
        settings?.codeFontSizePoints = points
        evaluateWhenReady(ViewerBridge.applyCodeFontScript(family: family, points: points))
    }

    /// CSV/TSV の数値表示を変え、viewer.js へ反映する（現在の文書を描き直す）。
    public func applyCsvNumberFormat(grouping: Bool, negativeStyle: CsvNegativeStyle) {
        settings?.csvGrouping = grouping
        settings?.csvNegativeStyle = negativeStyle
        evaluateWhenReady(
            ViewerCsvBridge.applyCsvNumberFormatScript(grouping: grouping, negativeStyle: negativeStyle)
        )
    }

    /// JS から届いた検索トグルのライブ値を写す（JS へは送り返さない）。
    func record(findOptions: ViewerFindBridge.FindOptions) {
        settings?.findOptions = findOptions
    }

    /// JS から届いた見出しレベルのライブ値を写す（JS へは送り返さない）。
    func record(headingJumpLevels: HeadingJumpLevels) {
        settings?.headingJumpLevels = headingJumpLevels
    }

    /// 読み直しの直前に注入し直す user script。倍率はその時点の `pageZoom.desired`。
    func userScriptSources() -> [String]? {
        guard let settings else { return nil }
        return ViewerWebViewFactory.userScriptSources(options: .init(
            initialZoom: renderer.pageZoom.desired, settings: settings,
            features: renderer.rendererFeatures
        ))
    }

    private func evaluateWhenReady(_ script: String) {
        renderer.runWhenReady { [weak renderer] in
            renderer?.surface?.evaluateScript(script, completion: nil)
        }
    }
}
