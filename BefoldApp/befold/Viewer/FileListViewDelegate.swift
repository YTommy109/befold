import BefoldKit
import Foundation

/// サイドバー一覧(`FileListView`)の行操作の受け手。
///
/// 行ごとの操作(選択・移動・別の場所で開く・展開/畳み)はどれも受け手が
/// ViewerWindowController / SidebarNavigator に固定されているため、注入クロージャを
/// 1 本ずつ生やさずこのプロトコルへ畳む(`SidebarNavigatorHost` と同じ流儀)。
///
/// 表示切り替え(並び順・不可視ファイル・変更のみ・ツリー表示)も
/// 同じ理由でここへ畳んである(TASK-586)。**種別は `SidebarDisplayChange` の値で
/// 表し、メソッドは 1 本に保つ**——切り替えを 1 つ足すたびにプロトコルのメソッドが
/// 増えると、再び「注入クロージャを 1 本ずつ生やす」のと同じ形に戻る。
///
/// **既定実装は置かない。** 「ドリルダウン表示では展開が無い」という都合で
/// optional にすると、ツリー表示側の配線漏れがコンパイル時に落ちなくなる。
/// 表示モードによる出し分けは呼び出し側(`SidebarKeyAction`)が既に持っている。
@MainActor
protocol FileListViewDelegate: AnyObject {
    /// 行の選択が確定し、それがファイルだった。表示を追従させる。
    func fileListDidSelectFile(_ url: URL)
    /// 利用者がフォルダー行を選んだ。本文にそのフォルダーの一覧を出す(ADR 0013)。
    /// プログラムからの選択(切替後の同期など)では呼ばれない。
    func fileListDidSelectFolder(_ url: URL)
    /// フォルダー行へ降りる / 上位フォルダーへ戻る。一覧のルートが動く。
    func fileListDidRequestNavigation(to url: URL)
    /// 選択行を別のタブ/ウィンドウで開く。開き先は disposition で受ける
    /// (開き先を増やしてもメソッドが増えない)。
    func fileListDidRequestOpenElsewhere(_ url: URL, disposition: OpenDisposition)
    /// ツリー表示でフォルダ行を展開する。実際の列挙と行の組み直しは
    /// `SidebarNavigator.expandFolder` が行う。
    func fileListDidRequestExpand(_ entry: FileListEntry)
    /// ツリー表示でフォルダ行を畳む。
    func fileListDidRequestCollapse(_ entry: FileListEntry)
    /// サイドバーヘッダーからの表示切り替え要求。種別は引数の列挙で表す。
    ///
    /// **1 段包んだ `SidebarDisplayRequest` は置かない(TASK-593.1)。** 包みは
    /// 「表示 4 値ではないがヘッダーから来る切り替え」であるスライドモードを
    /// 混ぜないために要ったもので、スライドモードが専用ウィンドウへ移った今、
    /// ここを通るのは `SidebarDisplayChange` だけになった。
    func fileListDidRequestDisplayChange(_ change: SidebarDisplayChange)
    /// いまの比較基準(窓ごとのライブ値)。「変更のあるファイルのみ」メニューのチェックと
    /// ツールチップが読む。FileListModel へ写しを持たない(真実の源を 2 つにしない)。
    var comparisonTarget: GitComparisonTarget { get }
    /// ヘッダーのボタンを押したときのショートカット表示。
    var shortcutHint: ShortcutHintModel { get }
    /// 比較基準の変更要求。基準は表示 4 値ではないので `SidebarDisplayChange` に載せない。
    func fileListDidRequestComparisonTarget(_ target: GitComparisonTarget)
}
