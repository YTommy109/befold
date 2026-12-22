import AppKit
@testable import befold
import Testing

/// 支援技術からの「メニューを表示」を、対象の行への右クリックとして表へ渡す(TASK-960)。
@Suite
@MainActor
struct SidebarTableFocuserContextMenuTests {
    /// 右クリックを受けた行を記録する。本物の処理へ渡すとメニューの追跡でテストが止まる。
    private final class SpyTableView: NSTableView, NSTableViewDataSource {
        private(set) var rightClickedRows: [Int] = []

        override func rightMouseDown(with event: NSEvent) {
            rightClickedRows.append(row(at: convert(event.locationInWindow, from: nil)))
        }

        func numberOfRows(in _: NSTableView) -> Int {
            50
        }
    }

    /// `table` を、50 行のうち一部だけが見える大きさのスクロールビューへ入れる。
    private func embed(_ table: SpyTableView) -> (SidebarTableFocuser, NSScrollView) {
        table.addTableColumn(NSTableColumn(identifier: .init("name")))
        table.dataSource = table
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
        scroll.documentView = table
        table.reloadData()
        table.tile()
        let focuser = SidebarTableFocuser()
        focuser.tableView = table
        return (focuser, scroll)
    }

    @Test("指定した行の上で右クリックする。スクロールした後も同じ行に当たる")
    func rightClicksRequestedRow() {
        let table = SpyTableView()
        let (focuser, scroll) = embed(table)
        defer { withExtendedLifetime(scroll) {} }

        focuser.openContextMenu(row: 2)
        table.scrollRowToVisible(40)
        focuser.openContextMenu(row: 40)

        #expect(table.rightClickedRows == [2, 40])
    }

    @Test("見えていない行と存在しない行では、別の行のメニューを開かない")
    func ignoresRowsThatAreNotVisible() {
        let table = SpyTableView()
        let (focuser, scroll) = embed(table)
        defer { withExtendedLifetime(scroll) {} }

        focuser.openContextMenu(row: 40)
        focuser.openContextMenu(row: 50)

        #expect(table.rightClickedRows.isEmpty)
    }
}
