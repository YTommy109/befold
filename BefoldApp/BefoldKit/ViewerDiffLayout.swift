import Foundation

/// git 差分表示のレイアウト。描画のたびに `ViewerRenderOptions.diffLayout` として render() へ渡し、
/// 選んだ値は `DiffDisplayPreference` が rawValue で保存する(rawValue を変えると保存値が読めなくなる)。
public enum ViewerDiffLayout: String, Sendable, CaseIterable, Encodable {
    /// 1 列に追加・削除を並べる。
    case inline
    /// 左右に分割して並べる。
    case sideBySide = "side-by-side"
}
