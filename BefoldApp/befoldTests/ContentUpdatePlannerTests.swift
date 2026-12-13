import BefoldKit
@testable import BefoldRenderKit
import BefoldTestSupport
import Foundation
import Testing

/// ContentUpdatePlanner の純粋判定のうち、差分未確定(pending)中の見送り規則を固定する
/// (TASK-407 / TASK-942)。未確定の間は、描画済みの表示があれば入力の種類を問わず .skip で
/// 前の表示を残す(モード切替だけでなく、ファイル切替・内容更新も)。未描画(空のミラー)の
/// ときだけ描画へ進む(見送ると空白になる)。
@Suite(testTimeLimit())
struct ContentUpdatePlannerTests {
    private static let truncation = TruncationState(isTruncated: false, lineCount: 0, failed: false)
    private static let file = URL(fileURLWithPath: "/tmp/task407/doc.md")

    private static func makeInput(
        contentRevision: Int = 1,
        filePath: URL = file,
        isSourceMode: Bool = true,
        diffState: DiffState
    ) -> ContentUpdateInput {
        ContentUpdateInput(
            content: "# doc", contentRevision: contentRevision, fileType: .markdown,
            filePath: filePath, documentID: nil, hasDeclaredHTMLCharset: nil, isSourceMode: isSourceMode,
            showLineNumbers: false, truncation: truncation, generation: 1, diffState: diffState
        )
    }

    /// レンダリング表示を描画済みのミラー(差分表示へ切り替える直前の状態)。
    private static func renderedMirror(
        isSourceMode: Bool = false,
        diffState: DiffState = .none
    ) -> RenderedStateMirror {
        RenderedStateMirror(
            contentRevision: 1, fileType: .markdown, filePath: file,
            showLineNumbers: false, isSourceMode: isSourceMode,
            truncation: truncation, diffState: diffState
        )
    }

    private static func plan(
        _ input: ContentUpdateInput, rendered: RenderedStateMirror, isDirectHTMLActive: Bool = false
    ) -> UpdatePlan {
        ContentUpdatePlanner.plan(
            input: input, rendered: rendered, pendingAppend: nil,
            isDirectHTMLActive: isDirectHTMLActive, features: .allEnabled
        )
    }

    @Test("未確定の間、モード切替だけの入力は見送って前の表示を残す")
    func pendingSkipsModeOnlyChange() {
        let plan = Self.plan(
            Self.makeInput(isSourceMode: true, diffState: .pending),
            rendered: Self.renderedMirror(isSourceMode: false)
        )
        #expect(plan == .skip)
    }

    @Test("ソース表示からの切替も未確定の間は見送る")
    func pendingSkipsWhenAlreadyInSourceMode() {
        let plan = Self.plan(
            Self.makeInput(isSourceMode: true, diffState: .pending),
            rendered: Self.renderedMirror(isSourceMode: true)
        )
        #expect(plan == .skip)
    }

    /// 差分表示のまま保存された内容が、最初の取得の着地前に届いた場合。描くと差分なしの
    /// ソースが一瞬出る。着地後の全文描画が最新の内容を描く。
    @Test("未確定の間は内容が変わった入力も見送る")
    func pendingSkipsWhenContentChanged() {
        let plan = Self.plan(
            Self.makeInput(contentRevision: 2, diffState: .pending),
            rendered: Self.renderedMirror()
        )
        #expect(plan == .skip)
    }

    /// TASK-942: 差分表示のままファイルを切り替えると、切替先の差分が着地するまで未確定になる。
    /// ここで描くと、切替先の分割前のソースが一瞬出てから左右分割へ切り替わる(ちらつき)。
    @Test("未確定の間はファイルを切り替えた入力も見送る")
    func pendingSkipsWhenFileChanged() {
        let plan = Self.plan(
            Self.makeInput(filePath: URL(fileURLWithPath: "/tmp/task407/other.md"), diffState: .pending),
            rendered: Self.renderedMirror(isSourceMode: true, diffState: DiffState(text: "@@", layout: .sideBySide))
        )
        #expect(plan == .skip)
    }

    @Test("未確定でも未描画(空のミラー)なら描画へ進む")
    func pendingRendersOnEmptyMirror() {
        let plan = Self.plan(
            Self.makeInput(diffState: .pending),
            rendered: RenderedStateMirror()
        )
        #expect(plan.isRender)
    }

    /// HTML の .rendered は直接 HTML モードで表示されるため、切替は exitDirectThenRender
    /// 分岐を通る。見送りがその分岐より前に無いと、HTML ファイルだけ中間描画が残る。
    @Test("直接HTMLモード中でも未確定のモード切替は見送る")
    func pendingSkipsWhileDirectHTMLActive() {
        let plan = Self.plan(
            Self.makeInput(isSourceMode: true, diffState: .pending),
            rendered: Self.renderedMirror(isSourceMode: false),
            isDirectHTMLActive: true
        )
        #expect(plan == .skip)
    }

    @Test("差分が確定した入力は一度の描画で反映される")
    func resolvedDiffRenders() {
        let diff = DiffState(text: "@@ -1 +1 @@\n-old\n+new\n", layout: .inline)
        let plan = Self.plan(
            Self.makeInput(isSourceMode: true, diffState: diff),
            rendered: Self.renderedMirror(isSourceMode: false)
        )
        #expect(plan.isRender)
    }

    @Test("差分なしと確定した入力はプレーンなソース表示を描画する")
    func resolvedUnavailableRenders() {
        let plan = Self.plan(
            Self.makeInput(isSourceMode: true, diffState: .none),
            rendered: Self.renderedMirror(isSourceMode: false)
        )
        #expect(plan.isRender)
    }
}

private extension UpdatePlan {
    /// 全文 render かどうか(付随する RenderRequest の中身はここでは問わない)。
    var isRender: Bool {
        if case .render = self { return true }
        return false
    }
}
