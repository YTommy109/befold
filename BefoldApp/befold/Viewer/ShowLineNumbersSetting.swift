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

    /// applyOverride 実行中だけ true になり、didSet の永続化書き込みを抑止する。
    private var suppressPersistence = false

    var isEnabled: Bool {
        didSet {
            guard !suppressPersistence else { return }
            recording.record(isEnabled)
        }
    }

    init(binding: WindowDefaultBinding<Bool>) {
        recording = binding.recording
        isEnabled = binding.initialValue
    }

    /// CLI の `--line-numbers`/`--no-line-numbers` から渡される、この起動限りの上書きを適用する。
    /// didSet(永続化)を経由しないため、保存済みのグローバル設定は書き換えない。
    /// store が呼び出し元から明示注入された場合でも、この起動限りの上書きが確実に反映される
    /// よう、store 生成後に呼び出す想定。
    func applyOverride(_ value: Bool) {
        suppressPersistence = true
        isEnabled = value
        suppressPersistence = false
    }
}
