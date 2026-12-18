@testable import befold
import BefoldKit
@testable import BefoldRenderKit
import BefoldTestSupport
import Foundation
import Testing

/// HTML のスクリプトを実行していないという案内を出す条件(TASK-957)。
@MainActor
@Suite
struct ScriptsDisabledNoticeTests {
    private static let scripted = "<script>draw()</script>"
    private static let page = URL(fileURLWithPath: "/mock/page.html")

    /// 実際の読み込み経路を通して表示状態へ着地させる。
    private func land(_ contents: String, at url: URL = page, in state: ViewerContentState) async {
        let fileType = FileType(url: url)
        let outcome = await ViewerLoadPipeline.load(
            ViewerLoadPipeline.Inputs(
                resolved: url, fileType: fileType,
                fileReader: InMemoryFileReader(files: [url.path: contents]),
                chunkedReaderFactory: { cache, _ in try StringChunkReader(cache: cache) },
                isPDFReadable: { _ in true }
            ),
            host: .app
        )
        guard let display = ViewerContentState.DisplayState(outcome: outcome, fileType: fileType) else {
            Issue.record("表示状態にならなかった: \(outcome)")
            return
        }
        state.finishLoading(url: url, documentID: 1)
        _ = state.applyDisplayState(display)
    }

    @Test("レンダリング表示では出し、ソース表示では出さない")
    func followsDisplayMode() async {
        let state = ViewerContentState()
        await land(Self.scripted, in: state)

        #expect(state.showsScriptsDisabledNotice(isSourceMode: false))
        #expect(!state.showsScriptsDisabledNotice(isSourceMode: true))
    }

    @Test("再読み込みでスクリプトの有無が変わると追従する")
    func followsReload() async {
        let state = ViewerContentState()
        await land("<p>a</p>", in: state)
        #expect(!state.showsScriptsDisabledNotice(isSourceMode: false))

        await land(Self.scripted, in: state)
        #expect(state.showsScriptsDisabledNotice(isSourceMode: false))

        await land("<p>b</p>", in: state)
        #expect(!state.showsScriptsDisabledNotice(isSourceMode: false))
    }

    @Test("別のファイルへ移ると消える", arguments: ["next.html", "next.md", "next.mmd"])
    func disappearsOnFileSwitch(name: String) async {
        let state = ViewerContentState()
        await land(Self.scripted, in: state)

        await land("text", at: URL(fileURLWithPath: "/mock/\(name)"), in: state)

        #expect(!state.showsScriptsDisabledNotice(isSourceMode: false))
    }

    @Test("表示できないファイルへ変わると消える")
    func disappearsWhenRejected() async throws {
        let state = ViewerContentState()
        await land(Self.scripted, in: state)

        let rejected = try #require(
            ViewerContentState.DisplayState(outcome: .rejected(.fileTooLarge), fileType: .html)
        )
        _ = state.applyDisplayState(rejected)

        #expect(!state.showsScriptsDisabledNotice(isSourceMode: false))
    }

    /// 案内の条件は、実際にスクリプトを止める条件(直接 HTML モード)と同じでなければならない。
    @Test("スクリプトを止めるときだけ出す", arguments: ["html", "htm", "md", "svg", "xml", "mmd", "csv", "js"], [
        false, true,
    ])
    func matchesDirectHTMLMode(pathExtension: String, isSourceMode: Bool) async {
        let url = URL(fileURLWithPath: "/mock/page.\(pathExtension)")
        let state = ViewerContentState()
        await land(Self.scripted, at: url, in: state)

        #expect(state.showsScriptsDisabledNotice(isSourceMode: isSourceMode) == DirectHTMLModeController.shouldEnter(
            fileType: state.fileType, isSourceMode: isSourceMode, filePath: url, features: .allEnabled
        ))
    }
}
