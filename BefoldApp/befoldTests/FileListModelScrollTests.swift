import AppKit
@testable import befold
import BefoldTestSupport
import Foundation
import Testing

/// 選択を動かしても一覧がスクロールせず、選択行が可視領域の外に出たまま見えなくなる
/// 問題の回帰テスト(#414)。矢印キーは FileListView 側で `.handled` にしているため
/// NSTableView 自身の自動スクロールは走らず、選択の書き込み点から明示的に要求する。
@Suite
@MainActor
struct FileListModelScrollTests {
    /// scrollRowToVisible の要求行を記録するスパイ。スクロールビューに入っていない
    /// NSTableView は実際の可視領域が動かないため、遷移結果ではなく
    /// 「どの行を可視にするよう要求したか」を検証する。
    private final class SpyTableView: NSTableView {
        private(set) var scrolledRows: [Int] = []
        override func scrollRowToVisible(_ row: Int) {
            scrolledRows.append(row)
        }
    }

    /// 表の選択の書き直しを記録するスパイ(TASK-931)。nil は選択の解除。
    private final class SelectionSpyTableView: NSTableView {
        private(set) var selectedRows: [Int?] = []
        override var numberOfRows: Int {
            5
        }

        override var selectedRow: Int {
            selectedRows.last.flatMap(\.self) ?? -1
        }

        override func selectRowIndexes(_ indexes: IndexSet, byExtendingSelection extend: Bool) {
            selectedRows.append(indexes.first)
        }

        override func deselectAll(_ sender: Any?) {
            selectedRows.append(nil)
        }
    }

    private let directory = URL(fileURLWithPath: "/tmp/FileListModelScrollTests")

    private func makeEntries(_ count: Int) -> [FileListEntry] {
        (0 ..< count).map {
            FileListEntry(url: directory.appendingPathComponent("file\($0).mmd"), kind: .file)
        }
    }

    private func makeModel(entries: [FileListEntry]) -> (FileListModel, SpyTableView) {
        let model = FileListModel(currentDirectory: directory, entries: entries, selection: nil)
        let tableView = SpyTableView()
        model.tableFocuser.tableView = tableView
        return (model, tableView)
    }

    @Test("選択を動かすと、その行を可視にするようスクロールを要求する")
    func movingSelectionScrollsRowIntoView() async {
        let entries = makeEntries(100)
        let (model, tableView) = makeModel(entries: entries)

        model.selection = entries[80].id
        await drainMainQueue()

        #expect(tableView.scrolledRows == [80])
    }

    /// ⌘クリックの書き戻しを確定しなかった回、`List` がクリックした行へ動かしたハイライトを
    /// こちらの選択の行へ戻す(実測では戻さないとクリックした行に残った)。
    @Test("restoreTableSelection は表の選択を model.selection の行へ戻し、選択が無ければ外す")
    func restoreTableSelectionReselectsModelRow() async {
        let entries = makeEntries(5)
        let model = FileListModel(currentDirectory: directory, entries: entries, selection: entries[1].id)
        let tableView = SelectionSpyTableView()
        model.tableFocuser.tableView = tableView

        model.selectionState.restoreTableSelection()
        await drainMainQueue()
        model.selection = nil
        model.selectionState.restoreTableSelection()
        await drainMainQueue()

        #expect(tableView.selectedRows == [1, nil])
    }

    /// フォルダー再訪時の選択復元は、選択を書いたあとに一覧が届く。書いた瞬間の
    /// 一覧で行番号を引くと見つからず、スクロールが空振りする。
    @Test("一覧が届く前に選択を書いても、届いた一覧での行番号でスクロールを要求する")
    func selectionWrittenBeforeEntriesArriveScrollsToRowInNewList() async {
        let (model, tableView) = makeModel(entries: [])
        let entries = makeEntries(100)

        model.selection = entries[42].id
        model.setEntries(entries, for: directory, didFailEnumeration: false)
        await drainMainQueue()

        #expect(tableView.scrolledRows == [42])
    }

    /// 「visibleEntries の添字 = NSTableView の行番号」は、ツリー展開が入って行配列に
    /// 複数階層が混ざっても保たれなければならない(FileListModel.selectedRow)。
    /// depth はインデント量にしか効かず、行番号の数え方には一切関与しないことを押さえる。
    /// これが破れると、深い行を選んだときだけ別の行へスクロールする。
    @Test("depth の混ざった行配列でも、添字がそのまま行番号になる")
    func mixedDepthEntriesKeepIndexAsRowNumber() async {
        // 3 階層を深さ優先で畳んだ形。row 3 が depth 2 の行になる。
        let dirA = FileListEntry(url: directory.appendingPathComponent("a"), kind: .folder)
        let dirB = FileListEntry(url: directory.appendingPathComponent("a/b"), kind: .folder)
        let leaf = FileListEntry(url: directory.appendingPathComponent("a/b/deep.mmd"), kind: .file)
        let tail = FileListEntry(url: directory.appendingPathComponent("z.mmd"), kind: .file)
        let entries = SidebarRowBuilder.rows(
            rootChildren: [dirA, tail],
            expanded: [dirA.pathKey, dirB.pathKey],
            childrenByPathKey: [dirA.pathKey: [dirB], dirB.pathKey: [leaf]]
        )
        let (model, tableView) = makeModel(entries: entries)

        #expect(entries.map(\.depth) == [0, 1, 2, 0])

        model.selection = leaf.id
        await drainMainQueue()

        #expect(tableView.scrolledRows == [2])
    }

    /// ツリー表示では、開閉三角の状態を確定させるために visibleEntries が
    /// SidebarDisclosureResolver を通る。行の並びが変わらないことを、選択した深い行への
    /// スクロール要求が正しい行番号になることで押さえる(TASK-361.4 の AC #5)。
    @Test("開閉三角を持つ行配列でも、深い行の選択が正しい行番号へスクロールする")
    func scrollFollowsSelectionInTreeRows() async {
        let dirA = FileListEntry(url: directory.appendingPathComponent("a"), kind: .folder)
        let dirB = FileListEntry(url: directory.appendingPathComponent("a/b"), kind: .folder)
        let leaf = FileListEntry(url: directory.appendingPathComponent("a/b/deep.mmd"), kind: .file)
        let tail = FileListEntry(url: directory.appendingPathComponent("z.mmd"), kind: .file)
        let entries = SidebarRowBuilder.rows(
            rootChildren: [dirA, tail],
            expanded: [dirA.pathKey, dirB.pathKey],
            childrenByPathKey: [dirA.pathKey: [dirB], dirB.pathKey: [leaf]],
            showsDisclosure: true
        )
        let (model, tableView) = makeModel(entries: entries)

        #expect(model.visibleEntries.map(\.url.lastPathComponent) == ["a", "b", "deep.mmd", "z.mmd"])

        model.selection = leaf.id
        await drainMainQueue()

        #expect(tableView.scrolledRows == [2])
    }

    @Test("選択を消したときはスクロールを要求しない")
    func clearingSelectionDoesNotScroll() async {
        let entries = makeEntries(10)
        let (model, tableView) = makeModel(entries: entries)

        model.selection = nil
        await drainMainQueue()

        #expect(tableView.scrolledRows.isEmpty)
    }

    /// ツリー復元(TASK-481)では、選択の書き込みから何ランループも後に子リストが届いて
    /// はじめて選択行が生まれる。1 回の遅延評価では空振りするため、行が現れるまで要求を
    /// 保持し、一覧の差し替えを機に再試行する(フォルダー再訪の選択復元も同じ経路になる)。
    @Test("選択行が後のランループで届いた一覧に現れたときも、その行へスクロールを要求する")
    func scrollRetriesWhenSelectionAppearsInLaterEntries() async {
        let (model, tableView) = makeModel(entries: [])
        let entries = makeEntries(50)

        model.selection = entries[7].id
        await drainMainQueue()
        #expect(tableView.scrolledRows.isEmpty)

        model.setEntries(entries, for: directory, didFailEnumeration: false)
        await drainMainQueue()

        #expect(tableView.scrolledRows == [7])
    }

    /// 保持は一回性。可視化に成功した要求が残り続けると、以後の一覧差し替えのたびに
    /// 選択行へ引き戻され、ユーザーの手動スクロールが奪われる。
    @Test("スクロール済みの要求は、その後の一覧差し替えで再発火しない")
    func satisfiedScrollDoesNotRefireOnLaterEntries() async {
        let entries = makeEntries(10)
        let (model, tableView) = makeModel(entries: entries)
        model.selection = entries[3].id
        await drainMainQueue()
        #expect(tableView.scrolledRows == [3])

        model.setEntries(makeEntries(10), for: directory, didFailEnumeration: false)
        await drainMainQueue()

        #expect(tableView.scrolledRows == [3])
    }

    @Test("連続する選択は最後の行だけを強調し、非表示になった選択は表から外す")
    func selectionFollowsLatestVisibleRow() async {
        let entries = makeEntries(5)
        let model = FileListModel(currentDirectory: directory, entries: entries, selection: nil)
        let table = SelectionSpyTableView()
        model.tableFocuser.tableView = table
        model.selection = entries[1].id
        model.selection = entries[3].id
        await drainMainQueue()
        #expect(table.selectedRows == [3])
        model.transient.filterText = "file2"
        model.selection = entries[4].id
        await drainMainQueue()
        #expect(table.selectedRows == [3, nil])
        #expect(model.selection == entries[4].id)
        model.selection = entries[2].id
        await drainMainQueue()
        #expect(table.selectedRow == 0)
    }

    @Test("表が後から取り付けられたときも保留していた行に追従する")
    func selectionBeforeTableAttachment() async {
        let entries = makeEntries(5)
        let model = FileListModel(currentDirectory: directory, entries: entries, selection: nil)
        model.selection = entries[2].id
        await drainMainQueue()
        let table = SelectionSpyTableView()
        model.tableFocuser.tableView = table
        await drainMainQueue()
        #expect(table.selectedRows == [2])
    }
}
