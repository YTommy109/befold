import BefoldKit
import Foundation

/// ファイル毎の表示倍率を UserDefaults に永続化し、再起動後の復元に使う。
/// パスはシンボリックリンク解決後の絶対パスで正規化して保持する。
/// 保存件数には上限があり、超えたら最後に倍率を変えたのが最も古いファイルから忘れる(TASK-945.5)。
@MainActor
final class ZoomStore {
    /// 定数はすべて nonisolated。契約テスト(ViewerBridgeContractTests)が
    /// MainActor に並ばずに参照できるように(TASK-662.3)。
    /// 値の情報源は `ZoomLimits.standard`（viewer.js へも同じ値を注入する）。
    nonisolated static let defaultZoom = ZoomLimits.standard.default
    nonisolated static let minZoom = ZoomLimits.standard.min
    nonisolated static let maxZoom = ZoomLimits.standard.max
    nonisolated static let zoomStep = ZoomLimits.standard.step

    /// 保存するファイル数の上限。実測(2026-12-13)の保存件数は 2 件で、1 件 100 バイト程度なので
    /// 上限まで溜まっても 50KB に収まる。
    static let maximumCount = 500

    private let zooms: PathKeyedDictionary<Double>

    init(storage: any KeyValueStorage, maximumCount: Int = ZoomStore.maximumCount) {
        zooms = PathKeyedDictionary(storage: storage, key: SettingKeys.viewerZoomHistory, limit: maximumCount)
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
