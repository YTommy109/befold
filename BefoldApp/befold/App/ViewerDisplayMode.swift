import Foundation

/// プレビューエリアの表示モード。表示の側(レンダリング / ソース)と差分の有無の組で、
/// ツールバーの [レンダリング|ソース] + 差分ボタン、⌘1 / ⌘2 / ⌘3 がこの 2 軸を別々に動かす(TASK-934)。
///
/// 差分は表示の側ごとに成立するかが決まる従属状態であり、以前は
/// 「ソース表示 Bool（ファイル単位）」と「差分 ON/OFF Bool（アプリ全体）」の 2 値で持っていた。
/// 2 値だと `.rendered` 表示なのに差分だけ ON という不整合が**状態として表現できてしまい**、
/// 実行時のガードで握り潰すしかなかった。1 値の列挙にすることで、その組み合わせを
/// 型として作れなくする（この不変条件を守るためのテストは不要になる）。
/// 操作が 2 軸に分かれても値は 1 つのまま持ち、軸ごとの行き先は
/// `switchingSide(toSource:canSelect:)` / `togglingDiff(canSelect:)` が導く。
///
/// レンダラ（BefoldRenderKit）へはこの型を渡さない。RenderKit と QuickLook 拡張は
/// `isSourceMode: Bool` + `DiffState` の 2 入力で表示を決めており、差分の状態
/// （なし・未確定・あり）は既に `DiffState` が表現している。4 値をあちらへ押し込むと
/// appex まで巻き込むため、この型は本体アプリ層に閉じる。
enum ViewerDisplayMode: String, CaseIterable, Sendable {
    /// レンダリング表示（Markdown/Mermaid などを描画した状態）。
    case rendered
    /// ソース表示（原文をシンタックスハイライトして出した状態）。
    case source
    /// ソース表示に git 差分を重ねた状態。
    case diff
    /// レンダリング表示のまま git 差分を重ねた状態(TASK-483)。
    /// 成立する種別は `FileType.supportsRenderedDiff` で、降格は `supported(for:)` が行う。
    /// `.diff` の中の切替として持たず 4 つ目の値にしているのは、`isSourceMode` /
    /// `showsDiff` をモード値だけの関数に保つため(種別や別の保存値に依存させない)。
    case renderedDiff

    /// ソース相当の内容を出しているか。RenderKit 境界へ渡す Bool はこれ 1 箇所で導出する。
    var isSourceMode: Bool {
        self == .source || self == .diff
    }

    /// git 差分を重ねているか。
    var showsDiff: Bool {
        self == .diff || self == .renderedDiff
    }

    /// 表示の側(レンダリング / ソース)を選んだときの行き先(⌘1 / ⌘2 / ⌘U / ツールバー / TASK-934)。
    ///
    /// 差分の有無は保つ。移った側で差分を選べない種別(CSV/TSV のソース側、Mermaid などの
    /// レンダリング側)や git が使えないときは、側の選択を優先して差分を外す。
    /// 差分を残すために側の選択を握り潰すと、押したキーが効かないように見えるため。
    /// - Parameter canSelect: そのモードをいま選べるか(種別と git の可否を含む)。
    func switchingSide(toSource: Bool, canSelect: (ViewerDisplayMode) -> Bool) -> ViewerDisplayMode {
        let plain: ViewerDisplayMode = toSource ? .source : .rendered
        let withDiff: ViewerDisplayMode = toSource ? .diff : .renderedDiff
        return showsDiff && canSelect(withDiff) ? withDiff : plain
    }

    /// 差分のオン・オフ(⌘3 / ツールバーの差分ボタン / TASK-934)の行き先。
    ///
    /// いまの側を優先し、その側で選べなければ反対側へ移る(差分を描ける側へ寄せる)。
    /// どちらも選べなければ nil(押せない)。
    func togglingDiff(canSelect: (ViewerDisplayMode) -> Bool) -> ViewerDisplayMode? {
        let sides = [isSourceMode, !isSourceMode]
        let candidates: [ViewerDisplayMode] = sides.map { toSource in
            switch (showsDiff, toSource) {
            case (true, true): .source
            case (true, false): .rendered
            case (false, true): .diff
            case (false, false): .renderedDiff
            }
        }
        return candidates.first(where: canSelect)
    }
}
