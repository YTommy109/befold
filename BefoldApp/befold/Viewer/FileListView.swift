import AppKit
import BefoldKit
import BefoldRenderKit
import SwiftUI

struct FileListView: View {
    @Bindable var model: FileListModel
    /// 行操作(選択・移動・別の場所で開く・展開/畳み)と表示切り替えの受け手。
    /// ウィンドウ側(ViewerWindowController)が保持するため弱参照で持つ。
    weak var delegate: FileListViewDelegate?

    /// **delegate は必須引数(TASK-590)。** memberwise init に任せると `weak var` の
    /// 暗黙 `= nil` で `FileListView(model:)` がコンパイルも描画も通り、行操作も
    /// 表示切り替えもすべて捨てられる。渡し忘れをコンパイルエラーにする。
    init(model: FileListModel, delegate: FileListViewDelegate) {
        self.model = model
        self.delegate = delegate
    }

    /// 行操作の規則(選択の書き込み・開き方・delegate への配送)。View はジェスチャの認識と
    /// 行の組み立てだけを持ち、認識した操作はここへ渡す。
    var rowActions: FileListRowActions {
        FileListRowActions(model: model, delegate: delegate)
    }

    var body: some View {
        VStack(spacing: 0) {
            SidebarHeaderView(model: model, delegate: delegate)
            entryList
        }
    }

    /// 一覧が空のときの案内。文言の出し分けはプレビュー内フォルダー一覧
    /// (FolderListingView)と共有する(SidebarEmptyState)。片側にだけ理由の
    /// 出し分けを書くと、もう片方が「対応ファイルがありません」固定のまま残る。
    private var emptyStateView: some View {
        SidebarEmptyState(context: SidebarEmptyContext(model: model))
    }

    /// 一覧本体。**絞り込み結果は 1 回だけ採って List と空表示の判定で共有する。**
    /// 別々に `model.visibleEntries` を読むと body 1 回につき絞り込みが 2 回走る
    /// (TASK-418)。
    private var entryList: some View {
        entryList(showing: model.listSnapshot.visible)
    }

    /// List がスクロール先まで行を調べる段階では軽い値だけを返し、
    /// メニューやジェスチャの構築は各行の body 評価まで遅らせる。
    private struct SidebarRow: View {
        let list: FileListView
        let entry: FileListEntry

        var body: some View {
            list.row(for: entry)
        }
    }

    private func row(for entry: FileListEntry) -> some View {
        // 行インセットをゼロにして同等のパディングを行コンテンツ側へ移し、
        // contentShape が行の全幅を覆うようにする。インセット部分をダブル
        // クリックしたとき選択だけされて移動しない取りこぼしを防ぐ。
        FileListEntryRow(
            entry: entry, gitStatus: { model.gitStatus?.fileStatus(at: entry.pathKey) },
            gitFolderStatus: { model.gitStatus?.folderStatus(at: entry.pathKey) }
        )
        .padding(.horizontal, SidebarRowIndent.rowHorizontalPadding)
        .padding(.vertical, 2)
        .contentShape(.rect)
        .background(SidebarTableViewLocator { tableView in
            guard model.tableFocuser.tableView !== tableView else { return }
            // ツリーも平坦な行の列で、字下げは FileListEntryRow が深さに応じて描く。
            // AppKit が挿入のたびに階層を調べ直さないよう、行の組み立てが終わってから設定する。
            if let outline = tableView as? NSOutlineView {
                DispatchQueue.main.async { [weak outline] in
                    outline?.indentationPerLevel = 0
                }
            }
            model.tableFocuser.tableView = tableView
            model.selectionState.restoreTableSelection()
        })
        .simultaneousGesture(singleTapGesture(for: entry))
        .simultaneousGesture(doubleTapGesture(for: entry))
        // メニューは一覧に 1 つだけなので、支援技術からの「メニューを表示」は行が中継する。
        .accessibilityAction(.showMenu) {
            guard let row = model.tableRow(of: entry.id) else { return }
            model.tableFocuser.openContextMenu(row: row)
        }
    }

    private func entryList(showing entries: [FileListEntry]) -> some View {
        List(selection: tableSelection) {
            ForEach(entries, id: \.url) { entry in
                SidebarRow(list: self, entry: entry)
            }
            // 行の余白は一覧全体で共通。画面外の行の body を評価させない。
            .listRowInsets(EdgeInsets())
        }
        // 行ごとに `.contextMenu` を付けると、行を作るたびにメニューの準備も走る。
        // 一覧に 1 つだけ付け、右クリックした行の ID から組み立てる。
        .contextMenu(forSelectionType: FileListEntry.ID.self) { ids in
            if let entry = entries.first(where: { ids.contains($0.id) }) {
                SidebarContextMenu(entry: entry, model: model, delegate: delegate)
            }
        }
        .overlay {
            if entries.isEmpty {
                emptyStateView
                    .allowsHitTesting(false)
            }
        }
        .onKeyPress { keyPress in
            handleKeyPress(keyPress)
        }
    }

    // MARK: - Click

    /// 開閉三角のクリックが起こす動作。三角の上でなければ nil(＝行本体のクリック)。
    ///
    /// GUI 層は自動テスト対象外なので、「三角の無い行では左端をクリックしても開閉しない」
    /// はこの関数のユニットテストが唯一の測り方になる。
    ///
    /// **座標だけで決めない。** ドリルダウン表示とプレビュー内のフォルダー一覧
    /// (FolderListingView)には三角が無く、同じ位置は行本体の一部でしかない。
    func disclosureAction(for entry: FileListEntry, atX offsetX: CGFloat) -> SidebarKeyAction? {
        guard entry.disclosure != nil else { return nil }
        guard SidebarRowIndent.isWithinDisclosure(offsetX: offsetX, depth: entry.depth) else {
            return nil
        }
        return SidebarKeyAction.disclosureToggleAction(target: SidebarKeyAction.Target(entry: entry))
    }

    /// シングルクリックで行を選択し、ファイルなら開く。
    /// List の選択バインディング任せにせず自前で選択を書くことで、
    /// プログラム的な選択更新とクリックが競合しても確実に反応させる。
    ///
    /// 開閉三角の上だけは選択を動かさず開閉だけを行う(Finder と同じ)。位置が要るため
    /// `TapGesture` ではなく `SpatialTapGesture` を使う。**判定を子ビュー側の
    /// ジェスチャに分けない**——行の修飾は `simultaneousGesture` なので、子が取っても
    /// 行のタップが同時に発火して選択まで走る。
    private func singleTapGesture(
        for entry: FileListEntry
    ) -> some Gesture {
        SpatialTapGesture(coordinateSpace: .local).onEnded { value in
            if let action = disclosureAction(for: entry, atX: value.location.x) {
                // 開閉は entries を差し替えるので、List がクリックの処理を終える前に
                // 触らないよう次のランループへ回す(固定待ちは不要)。
                DispatchQueue.main.async {
                    rowActions.perform(action, on: entry)
                }
                return
            }
            // SpatialTapGesture は修飾キーを運ばないため、ハンドラ実行時(同期)の
            // 押下状態を読む(HistoryButtonView.mouseDown と同じイベント時読み)。
            rowActions.handleRowTap(entry, modifiers: NSEvent.modifierFlags)
        }
    }

    /// `List` へ渡す選択。**素の `$model.selection` を渡してはならない。**
    ///
    /// SwiftUI の `List` は裏の NSOutlineView の選択変更(`outlineViewSelectionDidChange`)を
    /// この binding へ書き戻す。素のバインドだと、その書き戻しが「選択だけ動かして開かない」
    /// 経路になり、クリックのジェスチャ(`singleTapGesture`)が発火しなかった回に
    /// 「ハイライトは新しいファイル・本文とヘッダーは前のファイル」で固定される(issue #570)。
    /// setter を `FileListRowActions.commitSelection` へ通し、**テーブル発の選択変更を必ず開く経路と対にする。**
    ///
    /// モデルからの変更はスクロールと同時に表へ反映し、書き戻しは無視する。
    /// `.onChange(of: model.selection)` で代用できないのは
    /// この非対称が失われるためで、`SidebarPostSwitchSync.confirmSelection` のような
    /// 「切替後に選択を確定させる冪等処理」からも open が返って経路が循環する。
    ///
    /// **修飾キー付きのクリックが起こした書き戻しは確定しない(TASK-931)。** そのクリックは
    /// `FileListRowActions.handleRowTap` が「選択を動かさず別の場所で開く / 何もしない」として既に処理している。
    /// `List` は同じクリックで行の選択も変えて書き戻すので、ここで開くと起点のタブまで
    /// 同じファイルへ切り替わる。判定は書き戻しを起こしたイベントで行い、タップとの
    /// 前後関係やフラグには頼らない。確定しなかった回は表のハイライトだけがクリックした行に
    /// 残るため、表の選択を `model.selection` へ戻す。
    private var tableSelection: Binding<FileListEntry.ID?> {
        Binding(get: {
            // 変更のみ表示では選択によって一覧自体が変わる。それ以外では行の差分計算を避ける。
            model.display.showChangedFilesOnly ? model.selection : model.selectionState.tableValue
        }, set: { newValue in
            guard !model.tableFocuser.isApplyingSelection else { return }
            let event = NSApp.currentEvent
            let modifiers = event?.modifierFlags ?? []
            guard FileListRowActions.acceptsTableSelectionWrite(eventType: event?.type, modifiers: modifiers)
            else { return model.selectionState.restoreTableSelection() }
            rowActions.commitSelection(newValue)
        })
    }

    private func doubleTapGesture(
        for entry: FileListEntry
    ) -> some Gesture {
        SpatialTapGesture(count: 2, coordinateSpace: .local).onEnded { value in
            // 三角の上では何もしない。シングルタップ側が既に 2 回開閉しており、
            // ここでも動くと 1 回のダブルクリックで 3 回トグルされる。
            guard disclosureAction(for: entry, atX: value.location.x) == nil else { return }
            // return キーと同じ判断源を通す。別々に分岐を書くと、片方だけツリー対応して
            // 「ダブルクリックでは展開できない」という穴が残る(TASK-320 と同型)。
            let action = SidebarKeyAction.doubleClickAction(
                target: SidebarKeyAction.Target(entry: entry), mode: model.display.layoutMode
            )
            // List が 2 クリック目のイベント処理を終える前に entries を
            // 差し替えないよう、次のランループまで遅延する(固定待ちは不要)。
            DispatchQueue.main.async {
                rowActions.perform(action, on: entry)
            }
        }
    }
}
