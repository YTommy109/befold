import AppKit
import BefoldKit

/// サイドバーの行に対する利用者の操作(クリック・テーブル発の選択・行の動作)を、
/// 選択の書き込みと delegate への配送へ結び付ける型。
///
/// `FileListView` から分けているのは、ここが描画もジェスチャの認識も持たず、
/// 「どの操作で選択を動かし、どの経路で開くか」の規則だけを持つから。View は行の
/// 組み立てとジェスチャの認識を担い、認識した操作をここへ渡す。キーボード操作
/// (`FileListView+Keyboard`)も行き先はここを通る。
@MainActor
struct FileListRowActions {
    let model: FileListModel
    /// 行操作の受け手。ウィンドウ側(ViewerWindowController)が保持するため弱参照で持つ。
    /// 生成は `FileListView.rowActions` だけで、渡し忘れは `FileListView` の init の
    /// 必須引数が止める(TASK-590)。
    weak var delegate: FileListViewDelegate?

    /// 行の動作(展開・畳み・フォルダーへの移動)を delegate へ配る。
    /// シングルクリックとダブルクリックが同じ表を通るようにするための 1 箇所。
    func perform(_ action: SidebarKeyAction, on entry: FileListEntry) {
        switch action {
        case .navigateInto: delegate?.fileListDidRequestNavigation(to: entry.url)
        case .expand: delegate?.fileListDidRequestExpand(entry)
        // 展開済みのフォルダをもう一度指したら畳む(開閉のトグル)。
        case .collapse: delegate?.fileListDidRequestCollapse(entry)
        default: break
        }
    }

    /// 行本体のタップ。修飾キーで開き方を振り分ける(TASK-482)。対応表はビューア内
    /// リンクと同じ `OpenDisposition` にあり、ここに独自の表を作らない。
    /// ⌃ はコンテキストメニューの担当なので何もしない(`DirectHTMLLinkPolicy` と
    /// 同じく `OpenDisposition` へ渡す前に弾く)。⌘ / ⌘⇧ は選択を動かさず別の場所で開く
    /// (フォルダー行はその一覧 / TASK-930.8)。選択はこのウィンドウの提示に合わせたまま保つ。
    /// テストから修飾キーを渡して呼べるよう internal。
    func handleRowTap(_ entry: FileListEntry, modifiers: NSEvent.ModifierFlags) {
        if modifiers.contains(.control) { return }
        let disposition = OpenDisposition(modifiers: modifiers)
        if disposition != .currentTab {
            open(entry, with: disposition)
            return
        }
        model.selection = entry.id
        presentSelected(entry)
        // List が選択を NSTableView へ反映し終える前に first responder を
        // 奪うと選択行とハイライトがズレるため、次のランループへ遅延する
        // (固定待ちは不要)。
        DispatchQueue.main.async {
            model.tableFocuser.focus()
        }
    }

    /// テーブル発の選択の書き戻しを確定してよいか。マウスクリック由来で、修飾キーが
    /// `handleRowTap` で選択を動かさない組み合わせ(⌃ / ⌘ / ⌘⇧)のときだけ false。
    /// キーボード由来の選択変更(矢印キー)は従来どおり確定する(issue #570)。
    static func acceptsTableSelectionWrite(eventType: NSEvent.EventType?, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard eventType == .leftMouseDown || eventType == .leftMouseUp else { return true }
        return !modifiers.contains(.control) && OpenDisposition(modifiers: modifiers) == .currentTab
    }

    /// テーブル発の選択変更を確定する。選択を書き、対象がファイルなら開く。
    ///
    /// 値が変わらない書き戻しでは何もしない。`List` は選択が変わらなくても書き戻すこと
    /// があり、そのたびに開くと切替のたびに二重で走る。テストから呼べるよう internal。
    ///
    /// 行の引き当てに `model.listSnapshot` を読まないこと。あれは絞り込みの評価点で、
    /// 「1 打鍵につき絞り込みは 1 回」(TASK-418)が破れる。索引を引く
    /// `entry(forPathKey:)` は O(1) で、観測依存の登録点としても公式の入口。
    func commitSelection(_ newSelection: FileListEntry.ID?) {
        guard newSelection?.normalizedPathKey != model.selection?.normalizedPathKey else { return }
        model.selection = newSelection
        guard let key = newSelection?.normalizedPathKey, let entry = model.entry(forPathKey: key)
        else { return }
        presentSelected(entry)
    }

    /// 利用者が選んだ行を本文へ届ける。ファイルなら開き、フォルダーならその一覧を出す。
    /// クリック・矢印キー・j/k など、利用者が選択を変えるすべての経路から呼ぶことで
    /// 「選択は動くが表示が追従しない」状態を防ぐ。
    ///
    /// 本文はサイドバーの選択からは導かれない(ADR 0013)。フォルダー行を選んで一覧を
    /// 出すのも、ここから窓へ明示的に伝える。プログラムからの選択(切替後の同期・一覧の
    /// 着地)はここを通らないので、本文を動かさない。
    func presentSelected(_ entry: FileListEntry) {
        switch entry.kind {
        case .file: open(entry, with: .currentTab)
        case .folder: delegate?.fileListDidSelectFolder(entry.url)
        }
    }

    /// `disposition` に従って開く。`.currentTab` はファイル行だけを選択追従の経路
    /// (`fileListDidSelectFile`)へ配る(フォルダー行の提示は `presentSelected` の担当)。
    /// それ以外は選択を動かさない経路(`fileListDidRequestOpenElsewhere`)へ、ファイル行も
    /// フォルダー行も配る。フォルダーかどうかは受け手がファイルシステムで決める。
    func open(_ entry: FileListEntry, with disposition: OpenDisposition) {
        if disposition == .currentTab {
            guard entry.kind == .file else { return }
            delegate?.fileListDidSelectFile(entry.url)
        } else {
            delegate?.fileListDidRequestOpenElsewhere(entry.url, disposition: disposition)
        }
    }
}
