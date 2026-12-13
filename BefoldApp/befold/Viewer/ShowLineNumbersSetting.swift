import BefoldKit
import Foundation

/// 行番号付きコード表示を有効にするかどうかの設定。値は永続化する。
///
/// 粒度は**窓ごと**（`ViewerStore` が init で 1 つ生成して `let` で保持する）。保存値は
/// アプリ全体で 1 つ（`AppStores.lineNumberDefaults`）だが、生きている窓どうしを同期はしない —
/// 保存値は「次に窓を開くときの既定値」であり、他窓の操作が後から効かないようにするため
/// （ADR 0002「窓の状態」）。窓が受け取るのは出発点と、読み取りを持たない記録口だけ。
///
/// `@Observable` にしているのは、行番号のトグルが SwiftUI の再評価を引き起こす必要が
/// あるため（`ViewerContentView` が `store.showLineNumbers` を読む）。
@MainActor
@Observable
final class ShowLineNumbersSetting {
    private let recording: any WindowDefaultRecording<Bool>

    /// ライブ値。書き手は利用者の変更(`isEnabled` の set)と CLI の上書き(`applyOverride`)の 2 つ。
    private var value: Bool

    /// 利用者の変更は保存値へも記録する(次に開く窓の出発点)。
    var isEnabled: Bool {
        get { value }
        set {
            value = newValue
            recording.record(newValue)
        }
    }

    init(binding: WindowDefaultBinding<Bool>) {
        recording = binding.recording
        value = binding.initialValue
    }

    /// CLI の `--line-numbers`/`--no-line-numbers` による、この起動限りの上書き。ライブ値だけを
    /// 変え、記録口は呼ばない。store が注入された窓にも当たるよう、store の生成後に呼ぶ。
    func applyOverride(_ value: Bool) {
        self.value = value
    }
}
