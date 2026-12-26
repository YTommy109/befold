import BefoldKit
import Foundation

/// 窓の提示状態(表示モード・差分・倍率・スクロールの復元位置・行番号・回転)。
/// UI にバインドされ、SwiftUI が観測する。
///
/// 読み込みと監視は持たない(`DocumentSource`)。読み込みが確定させた表示状態
/// (content / fileType / filePath / rejectReason など)は `contentState` にあり、
/// この型は `DocumentSource` と同じ実体を init で受けて読むだけで、書き換えない。
@MainActor
@Observable
final class ViewerStore {
    /// プレビューエリアの表示モード（レンダリング / ソース / 差分）。
    /// 変更が SwiftUI の更新サイクルをトリガーし、ViewerWebView.updateContent での
    /// 分岐（HTML 直接ロード判定など）と差分の描画可否に使われる。
    ///
    /// ソース表示と差分表示を別々の Bool で持たないのは、`.rendered` なのに差分だけ ON という
    /// 不整合を状態として作れなくするため（`ViewerDisplayMode` の doc を参照）。
    var displayMode: ViewerDisplayMode = .rendered

    /// ソース表示中かどうか。レンダラ境界へ渡す Bool はここから導出する。
    var isSourceMode: Bool {
        displayMode.isSourceMode
    }

    /// git 差分を重ねて表示するモードかどうか。実際に差分が描けるかは `diffContent` にもよる。
    var showsDiff: Bool {
        displayMode.showsDiff
    }

    /// モード切替セグメント・メニューのチェックが指し示すべきモード。
    ///
    /// プレビューを持たない種別(.code)は `displayMode` が `.rendered` のままでも実際には
    /// ソースを出している。保存値としての `.rendered` をそのまま選択位置に使うと、
    /// 選べない(無効な)レンダリングセグメントが選択済みに見える。表示のためだけの導出で、
    /// 保存値は書き換えない。
    var effectiveDisplayMode: ViewerDisplayMode {
        if displayMode == .rendered, showsCodeContent { return .source }
        return displayMode
    }

    /// ソース表示へ重ねる git 差分の取得状態と本文（unified diff）。取得は
    /// `ViewerDiffPresenter` が行い、ここへ結果だけを置く。取得が飛行中の間は
    /// `.pending` で、確定して描ける差分が無ければ `.unavailable`
    /// （表示は通常のソース表示になる）。
    ///
    /// 値は常に「いま開いているファイル」の差分であり、対象が変わる
    /// `ViewerDocumentPresenter.openDocument` で捨てる。取得は非同期なので、着地時の URL 一致確認（呼び出し側）だけでは
    /// 切替直後に前のファイルの差分が残る（開始時の無効化と着地時の確認は別物）。
    var diffContent: ViewerDiffContent = .unavailable

    /// 差分(とサイドバーのバッジ)が何と比べるか。窓ごとのライブ値で、永続化しない
    /// (新しい窓は常に `GitComparisonTarget.windowDefault` から始まる / TASK-353)。
    /// ファイル単位の記憶(`WindowPresentationMemory`)にも載せない: 基準は窓の設定であって
    /// ファイルの設定ではない。**書き込み口は `ViewerDocumentPresenter.setComparisonTarget(_:)` だけ**
    /// (サイドバーの取り直しと差分の降格を対にするため)。例外は窓の生成時の `CLIDisplayOverrides.seed(_:)`
    /// で、まだ何も取っていないので取り直しが要らない。
    var comparisonTarget: GitComparisonTarget = .windowDefault

    /// 行番号表示の設定(永続化と CLI の起動限り上書きを含む)。
    let lineNumbersSetting: ShowLineNumbersSetting

    /// 行番号付きコード表示を有効にするかどうか。実体は `lineNumbersSetting` が持つ。
    var showLineNumbers: Bool {
        get { lineNumbersSetting.isEnabled }
        set { lineNumbersSetting.isEnabled = newValue }
    }

    /// 表示中の文書のライブな倍率。**窓が生きている間はこの値が有効**で、ファイル単位の
    /// 保存値(`ZoomStore`)は「次にその文書を開くときの既定値」にすぎない
    /// (ADR 0002「文書の状態の規則」)。保存値を読んでここへ入れるのは、窓がその文書を
    /// 提示し始めるとき(オープン・ファイル切替)だけ。生きている窓が読み直すと、
    /// 他窓の操作が後から効いてしまう。
    var zoom: Double = ZoomStore.defaultZoom

    /// 次にファイル/モードの切替で描画するとき、JS へ渡すスクロール復元位置。
    /// `zoom` と同じ規則で、提示開始(オープン・ファイル切替・モード切替)のときだけ
    /// この窓の記憶(`WindowPresentationMemory`)から入れる。
    var scrollPositionToRestore: Double = 0
    /// 開いた直後に表示する行(CLI の `--line`)。配達は `ViewerRenderer.reveal` が通し番号で
    /// 一度きりにするので、ここは消さずに置いておく。
    var revealLineRequest: LineRevealRequest?
    /// PDF の面へ渡す回転角(0 / 90 / 180 / 270)。**ファイル自身の向きに足す角度**で、
    /// ページの最終的な角度ではない(#742)。提示開始時に窓の記憶から読み、回転操作の
    /// たびに面から追随させるライブ値。永続化はしない(`WindowPresentationMemory`)。
    /// PDF 以外では常に 0。
    var pdfRotation: Int = 0

    /// コード表示中(ソースモードまたはコード形式ファイル)かどうか。
    /// トップバーの表示可否と行番号メニューの有効判定が共有する。
    var showsCodeContent: Bool {
        if contentState.isRejected { return false }
        if isSourceMode { return true }
        if case .code = contentState.fileType { return true }
        return false
    }

    /// 読み込みが確定させた表示状態。書き手は `DocumentSource` で、ここは読むだけ。
    let contentState: ViewerContentState

    /// - Parameter lineNumbers: 行番号の出発点と記録口。窓を作るたびに `WindowDefault.binding()` で作る。
    /// - Parameter contentState: `DocumentSource.contentState` を渡す(同じ実体を読むため既定値を持たない)。
    init(lineNumbers: WindowDefaultBinding<Bool>, contentState: ViewerContentState) {
        lineNumbersSetting = ShowLineNumbersSetting(binding: lineNumbers)
        self.contentState = contentState
    }
}
