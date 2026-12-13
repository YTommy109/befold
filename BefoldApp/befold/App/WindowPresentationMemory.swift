import BefoldKit
import Foundation

/// **ウィンドウの生存期間だけ**覚えておく表示状態。スクロール位置・表示の側
/// （レンダリング / ソース）・回転はファイル単位で、差分の有無だけは窓に 1 つ持つ。
/// 差分を窓単位にするのは、差分を出したままファイルを次々に切り替えてレビューするため
/// （TASK-941）。
///
/// **表は「記憶の種類」で並べ、面（web / PDF）では分けない。** どの面がどれを使うかは
/// 能力（`ViewerCapabilities`）が決めることで、記憶の側は知らない。実際、回転を実際に
/// 使うのは今のところ PDF 面だけだが、それは `canRotate` が種別で決まる結果であって、
/// この型が PDF 専用の引き出しを持つということではない（TASK-574.3）。
///
/// スクロール位置は `scrollTop` の生ピクセル値で、内容・ウィンドウ幅・倍率・フォント
/// 設定のどれが変わっても意味を失う。表示モードは、ソース表示で見たいファイル
/// （コード種別）が保存値と無関係に常にソース表示になるため、永続化して得られる利得が
/// 小さい。どちらもアプリの再起動をまたいで復元すると害のほうが大きいので、
/// `UserDefaults` へは書かず、窓が閉じれば消える（TASK-565）。
///
/// **`UserDefaults` を引数にも stored property にも持たない。** 永続化できないことを
/// 型の依存で担保する。
///
/// **ファイル単位の値は窓の文書の記録(`DocumentRecord`)に置き、パスの表を持たない。**
/// リネームの追随は `WindowDocuments.rename(from:to:)` が記録の URL を書き換えるだけで済む
/// (TASK-947.2)。
///
/// **永続化する表示状態（倍率など）はここに入れない。**
/// それらは内容に依存しないユーザーの意図なので `ZoomStore` などの永続ストアが持つ。
/// 新しい候補が出たら、どちらの寿命なのかを決めてから足すこと。
///
/// 所有者は `ViewerDocumentPresenter`（窓ごとに 1 個）。記録の一覧は窓が持つものを受け取る。
/// `AppStores` から配ると全ウィンドウ共有になり、窓ごとの記憶という前提が崩れる。
/// 文書 1 つ分の表示の記憶。nil は「この窓ではまだ記憶していない」。
/// 置き場は文書の記録(`DocumentRecord.presentation`)で、読み書きは `WindowPresentationMemory` が行う。
struct DocumentPresentationState {
    var renderedPosition: Double?
    var sourcePosition: Double?
    var isSourceSide: Bool?
    var rotation: Int?
}

@MainActor
final class WindowPresentationMemory {
    /// この窓の文書の記録。ファイル単位の値の置き場。
    private let documents: WindowDocuments
    /// 差分を重ねるか。窓に 1 つで、ファイルを切り替えても持ち越す（TASK-941）。
    /// 書くのは差分のオン・オフ（⌘3 / `ViewerDocumentPresenter.toggleDiff`）と、CLI の
    /// 表示指定（`--diff` / `--source` / `--preview` = `ViewerDocumentPresenter.applyCLIDisplay`）だけ。
    /// 側の選択（⌘1 / ⌘2 / ⌘U）で差分が外れるのは、その側で差分を描けないからで、
    /// 差分を外す意図ではない（Mermaid のレンダリング側など）。
    var showsDiff = false

    init(documents: WindowDocuments) {
        self.documents = documents
    }

    /// 指定ファイル・モードのスクロール位置。記憶が無ければ 0（先頭）。
    func scrollPosition(for url: URL, mode: ViewerBridge.ViewMode) -> Double {
        switch mode {
        case .rendered: documents.record(for: url)?.presentation.renderedPosition ?? 0
        case .source: documents.record(for: url)?.presentation.sourcePosition ?? 0
        }
    }

    /// 指定ファイル・モードのスクロール位置を記憶する。
    /// レンダリング表示とソース表示は DOM 構造が異なり位置に連続性がないため、
    /// モードごとに別の値として独立して持つ。
    func setScrollPosition(_ position: Double, for url: URL, mode: ViewerBridge.ViewMode) {
        let record = documents.recordCreating(for: url)
        switch mode {
        case .rendered: record.presentation.renderedPosition = position
        case .source: record.presentation.sourcePosition = position
        }
    }

    /// 指定ファイルで示す表示モード。そのファイルの側（記憶が無ければレンダリング）に
    /// 窓の差分の有無を重ねて合成する。その種別で成立するかは見ない（`restoredDisplayMode`）。
    func displayMode(for url: URL) -> ViewerDisplayMode {
        switch (documents.record(for: url)?.presentation.isSourceSide ?? false, showsDiff) {
        case (false, false): .rendered
        case (true, false): .source
        case (true, true): .diff
        case (false, true): .renderedDiff
        }
    }

    /// 指定ファイルの表示の側（ソースなら true）を記憶する。差分の有無は `showsDiff` が持つ。
    func setSourceSide(_ isSource: Bool, for url: URL) {
        documents.recordCreating(for: url).presentation.isSourceSide = isSource
    }

    /// 指定ファイルの回転角(0 / 90 / 180 / 270)。記憶が無ければ 0(回していない)。
    /// 位置・表示モードと同じ寿命にするのは、回転も「その文書をいまどう見ているか」で
    /// あって、次に開いたときまで持ち越す意図ではないため(TASK-564.5)。
    /// 回せない面では常に 0 が返り、書かれることもない(`canRotate` が入口で塞ぐ)。
    func rotation(for url: URL) -> Int {
        documents.record(for: url)?.presentation.rotation ?? 0
    }

    /// 指定ファイルの回転角を記憶する。
    func setRotation(_ rotation: Int, for url: URL) {
        documents.recordCreating(for: url).presentation.rotation = rotation
    }

    /// 記憶済みモードを、その種別で実際に成立するモードまで降格して返す。
    /// 降格しても記憶は書き換えない。差分を描けない種別（画像など）を挟んでも、
    /// 窓の差分の有無が残るのはこのため。
    func restoredDisplayMode(for url: URL) -> ViewerDisplayMode {
        displayMode(for: url).supported(for: url)
    }
}
