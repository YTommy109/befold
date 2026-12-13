import BefoldKit
import Foundation

/// CSV/TSV テーブル表示の数値の見せ方(アプリ全体の設定)。
///
/// 右寄せは設定にしない(常時)。桁区切りの有無と負の数の表記だけを持つ。
/// `CodeFontPreference` と同じく UserDefaults を直に読み書きし、`didSet` で
/// 書き戻す。`@Observable` にはしないので、View 側は `@State` を持ち
/// `onChange` で書き戻す write-through 方式に倣うこと。
///
/// アプリ全体で 1 つであることは `AppStores` が唯一のインスタンスを持つことで
/// 担保する。注入先の初期化引数には**既定値を付けない**(既定値を付けると、
/// 渡し忘れがコンパイルエラーにならず静かに別インスタンスになる)。
@MainActor final class CsvNumberFormatPreference {
    private let storage: any KeyValueStorage

    /// 数値列に桁区切りを入れるか。既定はオン。
    var grouping: Bool {
        didSet { storage.set(grouping, for: SettingKeys.csvNumberGrouping) }
    }

    /// 負の数の表記。既定は通常表記。
    var negativeStyle: CsvNegativeStyle {
        didSet { storage.set(negativeStyle, for: SettingKeys.csvNegativeStyle) }
    }

    init(storage: any KeyValueStorage) {
        self.storage = storage
        grouping = storage.value(SettingKeys.csvNumberGrouping)
        negativeStyle = storage.value(SettingKeys.csvNegativeStyle)
    }
}
