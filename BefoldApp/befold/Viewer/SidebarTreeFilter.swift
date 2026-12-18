import Foundation

/// 絞り込みで残った行の**祖先**を足し戻す。
///
/// `FileListFilter` はフラットな配列に一様に効くため、ツリー展開した行配列に
/// そのまま掛けると **親フォルダ行だけが消えて子行が残る**。インデントだけが
/// 存在しない親を指す孤児行になるので、残った行の祖先は自分が条件に一致しなくても
/// 残す。
///
/// **`FileListFilter` 側には入れない。** あちらはサイドバーとプレビュー内の
/// フォルダー一覧が共有する型で、プレビューは 1 階層ぶんのフラットな一覧しか
/// 持たない。祖先の概念が無い場所へ祖先保持を持ち込むと、共有の意味が壊れる。
///
/// - Note: **祖先は「配列上の depth の連なり」で決める。pathKey の前置一致では
///   決めない。** 行の組み立て(`SidebarRowBuilder`)はシンボリックリンク越しの
///   循環を止めるために訪問済みキーで枝を打ち切るので、パス文字列の親子関係と
///   実際に並んでいる行の親子関係は一致が保証されない。同じ名前のフォルダが
///   別の階層に並ぶ場合も、前置一致では取り違える。
enum SidebarTreeFilter {
    /// - Parameters:
    ///   - filtered: 絞り込み後の行(元の順序を保っていること)。
    ///   - rows: 絞り込み前の行。深さ優先で畳まれた並びであること。
    static func keepingAncestors(
        of filtered: [FileListEntry], in rows: [FileListEntry]
    ) -> [FileListEntry] {
        // 素通しになる条件は「なるはず」ではなくコード上の分岐で担保する。
        // ここは body 評価・キー操作のたびに走る経路にある。
        guard filtered.count != rows.count else { return filtered }
        guard filtered.contains(where: { $0.depth > 0 }) else { return filtered }

        // 深さ優先の並びを逆にたどると、残した行より浅い最初の行がその親。
        // filtered も同じ順序なので、末尾から照合すれば ID の集合を作らずに済む。
        var remaining = filtered[...]
        var kept: [FileListEntry] = []
        kept.reserveCapacity(filtered.count)
        for row in rows.reversed() {
            if row.id == remaining.last?.id {
                remaining.removeLast()
            } else if row.depth >= (kept.last?.depth ?? 0) {
                continue
            }
            kept.append(row)
            if remaining.isEmpty, row.depth == 0 { break }
        }
        kept.reverse()
        return kept
    }
}
