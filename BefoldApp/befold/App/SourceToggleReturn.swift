/// cmd+U で離れた直前のモードと、その時のファイル。cmd+U はソース側（`.source` / `.diff`）と
/// レンダリング側（`.rendered` / `.renderedDiff`）を往復するので、どちら側から離れても記憶し、
/// 反対側へ戻るときに使う（差分を出していたなら差分へ戻る / TASK-483）。
/// 保存値からは復元できない: 離脱側の cmd+U が保存値を上書きするため（TASK-370）。
/// 記憶するのは `ViewerDocumentPresenter.toggleSourceView()`、捨てるのは
/// `ViewerDocumentPresenter.setDisplayMode(_:)`（cmd+U 以外のモード指定はすべてそこを通る）。この 2 つに閉じる。
/// ファイルはパスではなく文書の記録で覚える。リネームしても同じ文書として照合できる
/// (パスで覚えていた頃はリネームで戻り先が失われた / TASK-947.2)。
///
/// 窓ごとに 1 個で、`ViewerDocumentPresenter` が持つ。ここは記憶と照合の規則だけを持ち、
/// いまの文書・いまの側・選べるモードは呼び出し側から受け取る。
struct SourceToggleReturn {
    private var last: (document: DocumentRecord, mode: ViewerDisplayMode)?

    /// 離れた文書とモードを戻り先として覚える。
    mutating func remember(_ document: DocumentRecord, mode: ViewerDisplayMode) {
        last = (document, mode)
    }

    /// 戻り先を捨てる（モードを指定し直した時点で役目を終える）。
    mutating func forget() {
        last = nil
    }

    /// 記憶のうち、いま使えるもの。別ファイル・同じ側・選べないモードは使わない。
    /// - Parameter current: いま提示している文書の記録（無ければ nil）。
    func target(
        toSource: Bool, current: DocumentRecord?, canSelect: (ViewerDisplayMode) -> Bool
    ) -> ViewerDisplayMode? {
        guard let last, last.document === current else { return nil }
        guard last.mode.isSourceMode == toSource, canSelect(last.mode) else { return nil }
        return last.mode
    }
}
