@testable import befold
import Testing

/// ⌘1 / ⌘2 / ⌘U(側の切替)と ⌘3(差分のオン・オフ)の行き先(TASK-934)。
///
/// 種別ごとに「いま選べるモード」を与え、差分の有無 × 側の組み合わせで行き先を固定する。
/// 片側でしか差分を描けない種別では、側の選択を優先して差分を外し(⌘1 / ⌘2)、
/// 差分のオンは描ける側へ寄せる(⌘3)。
@Suite
struct ViewerDisplayModeTransitionTests {
    /// 種別ごとの選べるモード。git が使えないときは差分が両側とも選べない。
    enum Kind: CaseIterable {
        case markdown, csv, mermaid, code, markdownWithoutGit

        var selectable: Set<ViewerDisplayMode> {
            switch self {
            case .markdown: [.rendered, .source, .diff, .renderedDiff]
            case .csv: [.rendered, .source, .renderedDiff]
            case .mermaid: [.rendered, .source, .diff]
            // コードはレンダリング表示を持たず、常にソース(effectiveDisplayMode は .source)。
            case .code: [.source, .diff]
            case .markdownWithoutGit: [.rendered, .source]
            }
        }

        func canSelect(_ mode: ViewerDisplayMode) -> Bool {
            selectable.contains(mode)
        }
    }

    @Test("側の切替は差分の有無を保つ", arguments: [
        // (種別, いま, ソース側へ?, 行き先)
        (Kind.markdown, ViewerDisplayMode.rendered, true, ViewerDisplayMode.source),
        (.markdown, .source, false, .rendered),
        (.markdown, .renderedDiff, true, .diff),
        (.markdown, .diff, false, .renderedDiff),
        (.markdown, .diff, true, .diff),
        (.markdown, .renderedDiff, false, .renderedDiff),
    ])
    func switchingSideKeepsDiff(
        kind: Kind, current: ViewerDisplayMode, toSource: Bool, expected: ViewerDisplayMode
    ) {
        #expect(current.switchingSide(toSource: toSource, canSelect: kind.canSelect) == expected)
    }

    /// 移った側で差分を描けなければ差分を外す(側の選択を握り潰さない)。
    @Test("移った側で差分を描けなければ差分を外す", arguments: [
        (Kind.mermaid, ViewerDisplayMode.diff, false, ViewerDisplayMode.rendered),
        (.csv, .renderedDiff, true, .source),
        (.markdownWithoutGit, .diff, false, .rendered),
    ])
    func switchingSideDropsUnsupportedDiff(
        kind: Kind, current: ViewerDisplayMode, toSource: Bool, expected: ViewerDisplayMode
    ) {
        #expect(current.switchingSide(toSource: toSource, canSelect: kind.canSelect) == expected)
    }

    @Test("差分のオン・オフはいまの側を優先し、描けなければ描ける側へ寄せる", arguments: [
        // (種別, いま, 行き先)
        (Kind.markdown, ViewerDisplayMode.rendered, Optional(ViewerDisplayMode.renderedDiff)),
        (.markdown, .source, .diff),
        (.markdown, .renderedDiff, .rendered),
        (.markdown, .diff, .source),
        (.csv, .rendered, .renderedDiff),
        (.csv, .source, .renderedDiff),
        (.mermaid, .rendered, .diff),
        (.mermaid, .diff, .source),
        (.code, .source, .diff),
        (.code, .diff, .source),
    ])
    func togglingDiff(kind: Kind, current: ViewerDisplayMode, expected: ViewerDisplayMode?) {
        #expect(current.togglingDiff(canSelect: kind.canSelect) == expected)
    }

    /// git が使えなければ差分はオンにできないが、表示中の差分はオフにできる
    /// (git の状態が後から変わっても差分から抜けられなくならない)。
    @Test("git が使えないときはオンにできず、表示中ならオフにできる")
    func togglingDiffWithoutGit() {
        let kind = Kind.markdownWithoutGit
        #expect(ViewerDisplayMode.rendered.togglingDiff(canSelect: kind.canSelect) == nil)
        #expect(ViewerDisplayMode.source.togglingDiff(canSelect: kind.canSelect) == nil)
        #expect(ViewerDisplayMode.renderedDiff.togglingDiff(canSelect: kind.canSelect) == .rendered)
        #expect(ViewerDisplayMode.diff.togglingDiff(canSelect: kind.canSelect) == .source)
    }
}
