import Foundation

/// SidebarNavigator がファイル切替・現在ファイル参照を委譲する先。
/// ViewerWindowController が実装する。循環参照を避けるため SidebarNavigator からは weak 参照する。
@MainActor
protocol SidebarNavigatorHost: AnyObject {
    /// 現在表示中のファイル URL。performFileSwitch により変化するため都度参照する。
    /// 文書を持たない窓(空タブ・フォルダー窓)では nil。
    var currentFileURL: URL? { get }
    /// 現在表示中の文書の、この窓での記録(`WindowDocuments`)。無ければ作る。履歴が文書を
    /// パスではなく記録で指すために使う(リネームで履歴を書き換えないため / TASK-947.2)。
    /// 文書が無ければ nil。
    func recordCurrentDocument() -> DocumentRecord?
    /// 窓がいま本文に出しているもの(ADR 0013)。履歴の記録が読む。**読み取りだけ**で、
    /// サイドバーから意図を書く口は持たせない。
    var presentedTarget: PreviewTarget { get }
    /// サイドバー選択・履歴から要求されたファイル切替の実処理。
    /// 別ウィンドウで開いている・存在しないなど切替できなかった理由は結果で返る。
    @discardableResult
    func performFileSwitch(to url: URL) -> FileSwitchOutcome
    /// 戻る/進む履歴の状態が変化した。AppKit 側 UI(ツールバー)の更新契機。
    func historyStateDidChange()
    /// git 状態(サイドバーのバッジ)が反映された。表示中ファイルの差分など、
    /// バッジと同じ契機で取り直すべきものの更新点。
    ///
    /// 「バッジと差分の更新契機を 1 つにする」判断を、コンパイル時に守らせるための必須メソッド。
    /// 呼び分けを増やすと、契機がまた片方だけに増える(TASK-330)。
    func gitContextDidChange()
    /// この窓の差分の比較基準。git 状態の取得に使う(窓ごとに違うため、取得の発行時に読む)。
    var comparisonTarget: GitComparisonTarget { get }
}
