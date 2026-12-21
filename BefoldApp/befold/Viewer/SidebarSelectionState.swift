import BefoldKit
import Foundation

/// `SidebarSelectionState` が選択行の行番号を問う相手。行番号は絞り込み後の一覧で決まり、
/// 一覧を持つのはホスト(`FileListModel`)なので、そこだけを問う。
@MainActor
protocol SidebarSelectionHost: AnyObject {
    /// `selection` の行の、表の中での行番号。絞り込みで隠れていれば nil。
    func tableRow(of selection: FileListEntry.ID) -> Int?
}

/// サイドバーの選択(強調している行)と、その行を表で見せる追従(窓ごと)。
///
/// `FileListModel` から分けてあるのは、ここが一覧の中身も git 状態も持たず、「どの行を
/// 強調しているか」と「その行を表で見せる」だけを持つから(TASK-953)。行番号だけは
/// 一覧の絞り込み結果で決まるので、`SidebarSelectionHost` に問う。
@MainActor
@Observable
final class SidebarSelectionState {
    /// 選択中の行の ID(= URL)。Finder/CLI から開いたファイルの URL や
    /// restoreSelection のように、一覧を経由しない生の URL が入ってくる経路があるため、
    /// 書き込み時に native 裏打ちへ揃える。行との突き合わせで片側が NSString 裏打ちだと
    /// 比較のたびに Unicode 正規化が走る(344 件の実測で 1.93ms → 0.035ms)。
    ///
    /// **本文の提示はこの値から導かない**(ADR 0013)。選択はサイドバーの強調であって、
    /// 本文に何を出すかは窓の `PresentationIntent` が決める。
    var selection: FileListEntry.ID? {
        get {
            access(keyPath: \.selection)
            return tableValue
        }
        set {
            let normalized = newValue?.nativeBackedFileURL
            // 正規化キーは書き込み時に採る。一覧側(FileListEntry.pathKey)も構築時の
            // スナップショットであり、導出のたびに片側だけディスクを読み直すと、
            // 同じ入力から違う答えが出る(TASK-278)。
            pathKey = normalized?.normalizedPathKey
            // マクロの setter と同じく、同じ値では観測者へ知らせない(TASK-959)。
            // スクロールは同じ値でも行う(冪等な選択の確定でも選択行を見せる)。
            if normalized != tableValue {
                withMutation(keyPath: \.selection) { tableValue = normalized }
            }
            scrollSelectionIntoView()
        }
    }

    /// 一覧の再構築時にだけ読む選択値。通常の購読は selection を通す。
    @ObservationIgnored private(set) var tableValue: FileListEntry.ID?

    /// `selection` の `normalizedPathKey`。選択の書き込みと同時に更新する。
    @ObservationIgnored private(set) var pathKey: String?

    /// 行番号を問う相手。`FileListModel` が init の最後に自分を入れる。
    @ObservationIgnored weak var host: (any SidebarSelectionHost)?

    /// サイドバーの NSTableView への操作。`FileListModel.tableFocuser` と同じ実体。
    @ObservationIgnored private let tableFocuser: SidebarTableFocuser

    init(selection: FileListEntry.ID?, tableFocuser: SidebarTableFocuser) {
        let normalized = selection?.nativeBackedFileURL
        tableValue = normalized
        pathKey = normalized?.normalizedPathKey
        self.tableFocuser = tableFocuser
    }

    /// 選択行を可視領域へ入れる。選択の書き込み点(selection の setter)だけを通すので、
    /// 矢印キー・クリック・フィルター・フォルダー再訪時の選択復元が同じ経路で追従する。
    ///
    /// 矢印キーは FileListView.handleKey が `.handled` で受け切っており、裏の NSTableView に
    /// 届かないため AppKit 標準の自動スクロール(選択移動に伴う scrollRowToVisible)は走らない。
    /// SwiftUI の List も、選択バインディングが外から書き換わっただけではスクロールしない(#414)。
    ///
    /// 行番号は `FileListSnapshot.index(of:)` で採る(`SidebarSelectionHost` 経由)。キー操作側の
    /// 移動判定と同じ関数を通すので、「選択が隠れている」ときの扱いが 2 箇所に分かれない。
    private func scrollSelectionIntoView() {
        tableFocuser.scrollIntoView { [weak self] in self?.selectedRow() }
    }

    /// 表の選択行を `selection` へ戻す。テーブル発の選択の書き戻しを確定しなかったとき
    /// (`FileListView.tableSelection` / TASK-931)に呼ぶ。行番号は `scrollSelectionIntoView` と
    /// 同じく `FileListSnapshot.index(of:)` で採る。
    func restoreTableSelection() {
        tableFocuser.restoreSelection { [weak self] in self?.selectedRow() }
    }

    private func selectedRow() -> Int? {
        guard let host, let selection = tableValue else { return nil }
        return host.tableRow(of: selection)
    }
}
