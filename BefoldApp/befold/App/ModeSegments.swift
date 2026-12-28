import AppKit

/// モード切替セグメントに並べる表示の側(レンダリング / ソース)と、その順序。
/// 差分はセグメントではなく独立したオン・オフのボタン(⌘3)が担う(TASK-934)。
///
/// セグメントの添字・メニューのタグはこの配列の添字で解決し、`ViewerDisplayMode` の値そのものからは
/// 導かない。並びと個数を決めるのは `all` だけであり、添字を列挙の rawValue に直結させると、
/// 並びを変えた瞬間にソースを選んだつもりでレンダリングが選ばれるような静かな取り違えになる。
@MainActor
enum ModeSegments {
    static let all: [ViewerDisplayMode] = [.rendered, .source]

    /// いまのモードがどのセグメントに当たるか。差分の有無は問わず側だけで決める
    /// (`firstIndex(of:)` で引くと `.diff` / `.renderedDiff` が見つからず、無言で先頭が選ばれる)。
    static func index(for mode: ViewerDisplayMode) -> Int {
        all.firstIndex { $0.isSourceMode == mode.isSourceMode } ?? 0
    }

    /// View メニューの ⌘1 / ⌘2 が「どちらの側を選ぶ項目か」を運ぶタグ。キー(数字)も兼ねる。
    /// NSMenuItem.tag の既定値は 0 で「未設定」と区別できないため 1 から振る。
    static func menuItemTag(for side: ViewerDisplayMode) -> Int {
        index(for: side) + 1
    }

    /// メニュー項目のタグから側を復元する。該当が無ければ nil（他の項目のタグ）。
    static func side(menuItemTag tag: Int) -> ViewerDisplayMode? {
        all.indices.contains(tag - 1) ? all[tag - 1] : nil
    }

    /// 側のセグメントに使う SF Symbol 名。
    static func symbol(for side: ViewerDisplayMode) -> String {
        side.isSourceMode ? "chevron.left.forwardslash.chevron.right" : "doc.richtext"
    }

    static func labelKey(for side: ViewerDisplayMode) -> String.LocalizationValue {
        side.isSourceMode ? "toolbar.mode.source" : "toolbar.mode.preview"
    }

    static func command(for side: ViewerDisplayMode) -> ButtonCommand {
        side.isSourceMode ? .source : .rendered
    }

    /// View メニューの ⌘1 / ⌘2 の項目名のローカライズキー。
    static func menuLabelKey(for side: ViewerDisplayMode) -> String.LocalizationValue {
        side.isSourceMode ? "menu.view.showSource" : "menu.view.showRendered"
    }
}
