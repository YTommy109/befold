import Foundation

/// 絞り込みを 1 回だけ適用した結果のスナップショット。
///
/// サイドバーの 1 回のキー操作は、選択中の行の判定・移動先の決定・親行の探索と
/// 同じ一覧を何度も要る。これを `FileListModel.visibleEntries` の再評価で賄うと、
/// 1 打鍵ごとに `FileListFilter.apply`(数千件なら 1 件ずつ WildcardMatcher)が
/// 何度も走る。呼び出し側は先頭でこの型を 1 つ作り、以降は引数で渡す。
///
/// 祖先の足し戻しと開閉三角の確定は一致行の順序を変えない。先頭・末尾の
/// 一致行は filtered の両端の ID で引けるため、全行の ID 集合は作らない。
struct FileListSnapshot {
    /// サイドバーへ実際に並べる行。祖先の足し戻し・開閉三角の確定まで済んでいる。
    let visible: [FileListEntry]
    /// 絞り込みだけを適用した一覧(祖先の足し戻し・開閉三角の確定を含まない)。
    /// プレビューのフォルダー一覧へはこちらを渡す。
    let filtered: [FileListEntry]

    /// `entries` に絞り込みを 1 回だけ適用してスナップショットを作る。
    /// **この一覧の唯一の作り方**で、`FileListModel.visibleEntries` も
    /// `firstSelectable` もここから導く。呼び出し側が別々に
    /// `FileListFilter.apply` を呼ぶ形へ戻すと、同じ入力から違う答えが出る余地と、
    /// 1 打鍵で絞り込みが何度も走る問題(TASK-418)が戻る。
    ///
    /// **`FileListModel` ではなくここに置く**(TASK-443 の `parent(of:)` と同じ理由)。
    /// 組み立てと読み出しが同じ型に揃っていれば、絞り込みの答えを作る経路が 1 本に閉じる。
    ///
    /// - Parameter directory: `entries` を列挙したディレクトリ。絞り込みの基準に使う。
    static func make(
        entries: [FileListEntry],
        in directory: URL,
        filter: FileListFilter
    ) -> FileListSnapshot {
        // 絞り込みだけを適用した一覧(祖先の足し戻し・開閉三角の確定を含まない)。
        // プレビューのフォルダー一覧へはこちらを渡す。祖先を足し戻した配列を渡すと、
        // 「条件に一致しないフォルダ」がプレビューにも現れる一方、同じフォルダを
        // 自前列挙する経路では消えるため、1 ウィンドウ内に絞り込みの答えが 2 つ並ぶ
        // (サイドバーとプレビューで答えを 1 つにする TASK-288 の巻き戻し)。
        let filtered = filter.apply(to: entries, in: directory)
        // 順序が意味を持つ。祖先を足し戻してから開閉三角を確定させること。
        // 逆にすると、「名前は一致するが子が全部消えたフォルダ」の判定が、あとから
        // 足し戻した祖先を子として数えてしまう余地が残る。
        let visible = SidebarDisclosureResolver.resolving(
            SidebarTreeFilter.keepingAncestors(of: filtered, in: entries)
        )
        return FileListSnapshot(visible: visible, filtered: filtered)
    }

    private var firstSelectableIndex: Int? {
        guard let first = filtered.first else { return visible.indices.first }
        return visible.firstIndex { $0.id == first.id }
    }

    private var lastSelectableIndex: Int? {
        guard let last = filtered.last else { return visible.indices.last }
        return visible.lastIndex { $0.id == last.id }
    }

    var firstSelectable: FileListEntry? {
        firstSelectableIndex.map { visible[$0] }
    }

    var lastSelectable: FileListEntry? {
        lastSelectableIndex.map { visible[$0] }
    }

    /// `selection` の次の行。行き先が無ければ nil。
    ///
    /// **選択が無い場合と、絞り込みで選択行が隠れている場合は同じ扱い**にして
    /// 絞り込み結果の先頭を返す。両者を分けて後者を「行き先なし」にすると、
    /// 開いているファイルに一致しないパターンを打った時点でキーボードから
    /// 絞り込み結果へ到達できなくなる(TASK-418)。
    func next(after selection: FileListEntry.ID?) -> FileListEntry? {
        guard let index = index(of: selection) else { return firstSelectable }
        guard index + 1 < visible.count else { return nil }
        return visible[index + 1]
    }

    /// `selection` の前の行。行き先が無ければ nil。
    /// 選択が無い・隠れている場合は絞り込み結果の末尾を返す(`next` と対称)。
    func previous(before selection: FileListEntry.ID?) -> FileListEntry? {
        guard let index = index(of: selection) else { return lastSelectable }
        guard index > 0 else { return nil }
        return visible[index - 1]
    }

    /// `selection` の次の**ファイル行**。フォルダー行は飛ばす。端では nil(周回しない)。
    ///
    /// スライド窓の前後移動が使う(TASK-593.3)。**ここに置くのは `listSnapshot` を
    /// キー 1 回につき 1 度しか読まないため**(読むたびに再計算する / TASK-418)。
    /// 呼び出し側でループを書くと、1 回のキー操作で何度も読み直す形になりやすい。
    ///
    /// 選択行を引くのは最初の一度だけ。フォルダーのたびに先頭から探し直さない。
    func nextFile(after selection: FileListEntry.ID?) -> FileListEntry? {
        guard let start = index(of: selection).map({ $0 + 1 }) ?? firstSelectableIndex else { return nil }
        return visible[start...].first { $0.kind == .file }
    }

    /// `selection` の前の**ファイル行**。`nextFile(after:)` と対称。
    func previousFile(before selection: FileListEntry.ID?) -> FileListEntry? {
        guard let end = index(of: selection) ?? lastSelectableIndex.map({ $0 + 1 }) else { return nil }
        return visible[..<end].last { $0.kind == .file }
    }

    /// 指定した行の 1 つ上の階層にあたる行。無ければ nil。
    ///
    /// 判定に使うのは **配列上の depth の連なり**で、パス文字列の前置一致ではない。
    /// `visible` は深さ優先で並ぶ(SidebarRowBuilder)ため、対象より前にある
    /// 「depth がより小さい最後の行」が親にあたる。絞り込み中に祖先を足し戻す
    /// `SidebarTreeFilter.keepingAncestors` も同じ不変条件で動いており、判定源を
    /// 揃えておくと絞り込みの有無で答えが割れない。
    ///
    /// 最上位の行(depth 0。`..` を含む)には親が無いので nil を返す。ツリーの ← が
    /// ルートを変えないのはこの nil が `.ignored` になるからで、`..` を親として
    /// 返し始めると選択移動とルート移動が混ざる(TASK-408)。
    ///
    /// **`FileListModel` ではなくここに置くのが要点**(TASK-443)。モデル側に置くと
    /// 呼び出し側が手元のスナップショットを使えず `visibleEntries` を読み直すため、
    /// 「1 打鍵につき絞り込みは 1 回」(TASK-418)が ← キーの経路だけ破れる。
    func parent(of entryID: FileListEntry.ID) -> FileListEntry? {
        guard let index = visible.firstIndex(where: { $0.id == entryID }) else { return nil }
        let depth = visible[index].depth
        guard depth > 0 else { return nil }
        return visible[..<index].last { $0.depth < depth }
    }

    /// いま見えている行の中での位置。選択が無い・隠れているなら nil。
    ///
    /// 選択行のスクロール追従(`FileListModel`)もここを使う。List は `visible` を
    /// 1 セクションでそのまま描くため、この添字が NSTableView の行番号と一致する。
    func index(of selection: FileListEntry.ID?) -> Int? {
        guard let selection else { return nil }
        return visible.firstIndex { $0.id == selection }
    }

    /// `selection` に対応する見えている行。隠れていれば nil。
    func entry(for selection: FileListEntry.ID?) -> FileListEntry? {
        guard let index = index(of: selection) else { return nil }
        return visible[index]
    }
}
