import BefoldKit
import Foundation

/// ファイル毎の表示倍率を UserDefaults に永続化し、再起動後の復元に使う。
/// パスはシンボリックリンク解決後の絶対パスで正規化して保持する。
@MainActor
final class ZoomStore {
    /// 定数はすべて nonisolated。契約テスト(ViewerBridgeContractTests)が
    /// MainActor に並ばずに参照できるように(TASK-662.3)。
    /// 値の情報源は `ZoomLimits.standard`（viewer.js へも同じ値を注入する）。
    nonisolated static let defaultZoom = ZoomLimits.standard.default
    nonisolated static let minZoom = ZoomLimits.standard.min
    nonisolated static let maxZoom = ZoomLimits.standard.max
    nonisolated static let zoomStep = ZoomLimits.standard.step

    private let zooms: PathKeyedDictionary<Double>

    init(storage: any KeyValueStorage) {
        zooms = PathKeyedDictionary(storage: storage, key: SettingKeys.viewerZoomLevels)
    }

    /// 指定ファイルの保存済み倍率を返す。保存がなければデフォルト、範囲外は clamp する。
    func zoom(for url: URL) -> Double {
        guard let zoom = zooms.value(for: url) else { return Self.defaultZoom }
        return min(Self.maxZoom, max(Self.minZoom, zoom))
    }

    /// 指定ファイルの倍率を保存する。
    /// clamp は読み取り時(zoom(for:))に行うため、書き込み時はそのまま保存する。
    func setZoom(_ zoom: Double, for url: URL) {
        zooms.setValue(zoom, for: url)
    }

    /// ファイルの rename / move に伴い、旧パスの倍率を新パスへ引き継ぐ。
    func migrateZoom(from oldURL: URL, to newURL: URL) {
        zooms.migrateValue(from: oldURL, to: newURL)
    }
}
