/// 表示倍率の範囲と刻み。**情報源はここだけ。** viewer.js（`zoom.ts`）は
/// `script` が注入する `window._mmdZoomLimits` を読み、数値を自前で持たない（TASK-946.1）。
public struct ZoomLimits: Encodable, Sendable {
    public let min: Double
    public let max: Double
    public let step: Double
    public let `default`: Double

    public static let standard = ZoomLimits(min: 0.5, max: 2.0, step: 0.25, default: 1.0)

    /// viewer.html の読み込み前（atDocumentStart）に注入するスクリプト。
    public var script: String {
        ViewerBridge.assignGlobalScript("window._mmdZoomLimits", self)
    }
}
