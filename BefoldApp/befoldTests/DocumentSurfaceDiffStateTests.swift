@testable import befold
import BefoldKit
import BefoldRenderKit
import Testing

/// レンダラへ渡す差分の状態(`DocumentSurfaceStack.rendererDiffState`)。
///
/// viewer は「レンダリング表示 + 差分あり」をレンダリング差分として描く(TASK-483)。
/// そのため差分は差分モードのときだけ渡り、通常のレンダリング表示には漏れてはならない。
@MainActor
struct DocumentSurfaceDiffStateTests {
    private let diff = ViewerDiffContent.diff("@@ -1 +1 @@\n-a\n+b\n")

    @Test("レンダリング表示とソース表示には差分を渡さない", arguments: [ViewerDisplayMode.rendered, .source])
    func noDiffOutsideDiffModes(mode: ViewerDisplayMode) {
        #expect(DocumentSurfaceStack.rendererDiffState(
            mode: mode,
            content: diff,
            layout: .inline,
            isContentLanded: true
        ) == .none)
    }

    /// レンダリング差分は isSourceMode が false のまま差分を受け取る(viewer はこの組み合わせを
    /// レンダリング差分として描く)。
    @Test("レンダリング差分ではソース表示にせず差分を渡す")
    func renderedDiffPassesDiffWithoutSourceMode() {
        let state = DocumentSurfaceStack.rendererDiffState(
            mode: .renderedDiff,
            content: diff,
            layout: .inline,
            isContentLanded: true
        )
        #expect(state != .none)
        #expect(!ViewerDisplayMode.renderedDiff.isSourceMode)
    }

    /// レンダリング差分はレイアウトを使わないので、設定が左右分割でも固定値を渡す。
    /// 設定値を載せると、別の窓の ⌘\\ でこの窓まで全体を描き直す。
    @Test("レンダリング差分にはレイアウト設定を載せない")
    func renderedDiffIgnoresLayoutPreference() {
        let inline = DocumentSurfaceStack.rendererDiffState(
            mode: .renderedDiff,
            content: diff,
            layout: .inline,
            isContentLanded: true
        )
        let sideBySide = DocumentSurfaceStack.rendererDiffState(
            mode: .renderedDiff, content: diff, layout: .sideBySide, isContentLanded: true
        )
        #expect(inline == sideBySide)
        #expect(DocumentSurfaceStack.rendererDiffState(
            mode: .diff,
            content: diff,
            layout: .sideBySide,
            isContentLanded: true
        ) != inline)
    }

    @Test("ソース差分では差分を渡す")
    func sourceDiffPassesDiff() {
        #expect(DocumentSurfaceStack.rendererDiffState(
            mode: .diff,
            content: diff,
            layout: .inline,
            isContentLanded: true
        ) != .none)
    }

    /// TASK-942: 差分の取得はファイル切替の時点で始まるため、切替先の本文より先に差分が
    /// 着地しうる。本文が着地するまでは未確定として扱い、旧ファイルの本文に切替先の差分を
    /// 重ねない(差分なしの確定も同じ。分割前のソースを中間状態として描かない)。
    @Test(
        "本文が現在のファイルに着地するまでは差分を未確定として渡す",
        arguments: [ViewerDiffContent.diff("@@ -1 +1 @@\n-a\n+b\n"), .unavailable, .pending],
        [ViewerDisplayMode.diff, .renderedDiff]
    )
    func pendingUntilContentLands(content: ViewerDiffContent, mode: ViewerDisplayMode) {
        let state = DocumentSurfaceStack.rendererDiffState(
            mode: mode, content: content, layout: .sideBySide, isContentLanded: false
        )
        #expect(state == .pending)
    }

    /// 差分モードでなければ、着地前でも差分を渡さない(未確定にもしない)。未確定にすると
    /// 通常の表示でファイルを切り替えたときに描画が見送られる。
    @Test("差分モードでなければ着地前でも差分を渡さない", arguments: [ViewerDisplayMode.rendered, .source])
    func noPendingOutsideDiffModes(mode: ViewerDisplayMode) {
        let state = DocumentSurfaceStack.rendererDiffState(
            mode: mode, content: .unavailable, layout: .inline, isContentLanded: false
        )
        #expect(state == .none)
    }
}
