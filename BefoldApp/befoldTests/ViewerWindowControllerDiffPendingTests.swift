@testable import befold
import BefoldKit
import BefoldRenderKit
import BefoldTestSupport
import Foundation
import Testing

/// ルート解決を即座に成功させる索引。既定のフィクスチャ索引は /mock 配下で
/// リポジトリルートを返さず、取得へ到達しない。
final class ImmediateRootGitFileIndex: GitFileIndexing, @unchecked Sendable {
    func trackedFileIndex(forFileAt _: URL) -> SuffixPathIndex? {
        nil
    }

    func repositoryRoot(forFileAt url: URL) -> URL? {
        url.deletingLastPathComponent()
    }
}

/// 基準ディレクトリの解決を `gate` が開くまで止めるサイドバー用 git 読み取り。
/// コントローラ構築時に飛ぶ解決が「準備を終えてもまだ着地していない」状況を
/// 決定的に作るために使う(TASK-512)。
///
/// 同期の索引(`GitFileIndexing.repositoryRoot`)を `BlockingGate` で塞ぐ形にしない
/// (TASK-665)。ゲートを開くのはテスト本体がロードと差分取得を待ち終えた後で、
/// そこへ着くまでの時間は MainActor の順番待ちで決まる。当時の同期ゲートは壁時計の
/// 上限を持ち、並列実行ではその上限が混雑を測って切れていた(0.3 秒の上限で並列に回すと
/// 上限超過が 2 件、CI で落ちた形そのものが出る)。同期ゲートの上限はその後に撤去したが
/// (ADR 0012)、async の注入点がある箇所では専用スレッドを塞がない `AsyncGate` を先に選ぶ。
/// ハングはスイートの打ち切りが止める。
private struct SlowRootSidebarGitReading: SidebarGitReading {
    let gate: AsyncGate

    func repositoryRootLookup(forDirectoryAt url: URL) async -> GitRootLookup {
        await gate.wait()
        return .root(url)
    }

    func statuses(
        forDirectoryAt _: URL, target _: GitComparisonTarget, policy _: GitStatusRefreshPolicy
    ) async -> GitStatusResult {
        .empty
    }
}

/// `gated` のファイルだけ、ゲートが開くまで差分の取得を止める取得器。
/// 「切替先の本文は着地したが差分はまだ」という順序を、待ち時間に頼らず作る(TASK-942)。
private final class FileGatedDiffReader: GitDiffReading, @unchecked Sendable {
    private let gated: URL
    private let gate: BlockingGate

    init(gated: URL, gate: BlockingGate) {
        self.gated = gated
        self.gate = gate
    }

    func diff(forFileAt url: URL, in _: URL, target _: GitComparisonTarget) -> GitFileDiff? {
        if url == gated { _ = gate.waitUntilOpen() }
        return .diff("DIFF-\(url.lastPathComponent)")
    }
}

/// 差分取得の未確定(.pending)まわりの store 遷移(TASK-407)。
/// 取得経路そのものの回帰は ViewerWindowControllerDiffTests が受け持つ
/// (file_length / type_body_length の上限に達したため suite を分けている)。
@Suite(testTimeLimit())
@MainActor
struct ViewerWindowControllerDiffPendingTests {
    private let file = URL(fileURLWithPath: "/mock/note.md")

    /// 差分表示へ切り替えた契機で取得を登録したら、着地まで store は「未確定」を保持する
    /// (未確定の間、レンダラはモード切替だけの再描画を見送って前の表示を残す = TASK-407)。
    @Test("差分表示への切替は着地まで未確定として扱う")
    func marksDiffPendingUntilFetchLands() async {
        let controller = makeDiffModeController(
            prefix: "DiffPendingTests.lands", result: .diff("DIFF")
        )
        defer { controller.close() }
        await preparePresentedMarkdown(controller)

        controller.setDisplayMode(.diff)

        #expect(controller.store.diffContent == .pending)
        await controller.diffRefreshTask?.value
        #expect(controller.store.diffContent == .diff("DIFF"))
    }

    /// AC#3: 差分として描けない結果(変更なし・取得失敗)が着地したら「未確定」は
    /// 「差分なし」へ確定し、表示は通常のソース表示へ進める(未確定のまま固まらない)。
    @Test("差分なしの確定で未確定が解消される")
    func resolvesPendingToUnavailableWhenNoChanges() async {
        let controller = makeDiffModeController(
            prefix: "DiffPendingTests.noChanges", result: .noChanges
        )
        defer { controller.close() }
        await preparePresentedMarkdown(controller)

        controller.setDisplayMode(.diff)

        #expect(controller.store.diffContent == .pending)
        await controller.diffRefreshTask?.value
        #expect(controller.store.diffContent == .unavailable)
    }

    /// 確定差分を表示中の取り直し(保存などによる再取得)では未確定へ降格しない。
    /// 降格すると、着地までの間だけ差分ハイライトが消える中間状態が新たに生まれる。
    @Test("表示中の差分は取り直しで未確定に降格しない")
    func keepsDisplayedDiffDuringRefetch() async {
        let controller = makeDiffModeController(
            prefix: "DiffPendingTests.noDowngrade", result: .diff("DIFF")
        )
        defer { controller.close() }
        await preparePresentedMarkdown(controller)
        controller.setDisplayMode(.diff)
        await controller.diffRefreshTask?.value
        #expect(controller.store.diffContent == .diff("DIFF"))

        controller.refreshDiff()

        #expect(controller.store.diffContent == .diff("DIFF"))
        await controller.diffRefreshTask?.value
        #expect(controller.store.diffContent == .diff("DIFF"))
    }

    /// 取得飛行中(.pending)に差分表示を離れたら未確定が解消される。この経路の書き手は
    /// ViewerDocumentPresenter.applyDisplayMode と refresh() の guard の 2 つで二重に
    /// 被覆されている(片方を外しただけでは通る。両方外すと落ちることを実測済み)。
    /// pending が残留するとレンダラがモード切替を見送り続け、前の表示が固まったままになる。
    @Test("取得飛行中に差分表示を離れると未確定が解消される")
    func leavingDiffModeResolvesPending() async {
        let controller = makeDiffModeController(
            prefix: "DiffPendingTests.leave", result: .diff("DIFF")
        )
        defer { controller.close() }
        await preparePresentedMarkdown(controller)
        controller.setDisplayMode(.diff)
        #expect(controller.store.diffContent == .pending)

        controller.setDisplayMode(.source)

        #expect(controller.store.diffContent == .unavailable)
        // 離脱前に飛ばした取得が遅れて着地しても書き戻されない(着地時の一致確認)。
        await controller.diffRefreshTask?.value
        #expect(controller.store.diffContent == .unavailable)
    }

    /// TASK-512: サイドバーの基準ディレクトリ解決が遅れて着地しても、確定済みの
    /// 差分状態が未確定へ戻らない。準備ヘルパーが解決を待ち切っていないと、着地時の
    /// `gitContextDidChange()` → `refreshDiff()` が `.unavailable` を `.pending` へ
    /// 戻し、CI(負荷の高いマシン)でだけ落ちる。
    /// 修正(preparePresentedDocument の awaitSettled)を戻すと、最後の期待が
    /// `.pending` で落ちることを実測で確認している。
    @Test("サイドバーの基準ディレクトリ解決が遅れて着地しても確定状態が壊れない")
    func keepsResolvedDiffWhenBaseDirectoryResolutionLandsLate() async {
        let gate = AsyncGate()
        let controller = ViewerWindowControllerFixture(
            file: file, contents: "# note",
            defaults: makeIsolatedDefaults(prefix: "DiffPendingTests.lateResolve"),
            diffDisplayPreference: DiffDisplayPreference(
                defaults: makeIsolatedDefaults(prefix: "DiffPendingTests.lateResolve.pref")
            ),
            diffLoader: GitDiffLoader(reader: StubDiffReader(result: .noChanges)),
            gitFileIndex: ImmediateRootGitFileIndex(),
            sidebarGit: SlowRootSidebarGitReading(gate: gate)
        ).controller
        defer {
            gate.open()
            controller.close()
        }
        let prepared = Task { await preparePresentedMarkdown(controller) }
        // 準備が解決以外に待つもの(ロードと差分取得)が済んでから解決を着地させる。
        // 修正が無ければ準備はこの時点で抜けており、解決は準備の後に着地する。
        await controller.store.loadTask?.value
        await controller.diffRefreshTask?.value
        gate.open()
        await prepared.value

        // 準備を抜けた時点で解決は着地済み。ここが nil なら解決はまだ飛行中で、
        // 後から着地した `gitContextDidChange()` が確定済みの状態を `.pending` へ戻す
        // (CI で落ちた形そのもの)。共有ヘルパーの awaitSettled を外すとここで落ちる。
        #expect(controller.fileListModel.baseDirectory != nil)

        controller.setDisplayMode(.diff)
        await controller.diffRefreshTask?.value
        #expect(controller.store.diffContent == .unavailable)

        // 解決が残っていればここで着地する。待ち切れていれば即座に戻り、状態は動かない。
        await controller.sidebar.awaitSettled()

        #expect(controller.store.diffContent == .unavailable)
    }

    /// 取得へ到達できる差分表示用のコントローラ。
    /// TASK-941: 差分オンの窓でファイルを切り替えると、切替先の差分本文が取り直される。
    /// 切替は `openFile` が差分本文を捨てるため、取り直しが届かなければ差分モードのまま
    /// 本文が空になる(取り直しは提示開始が始め / TASK-942、git 状態の反映 = gitContextDidChange も運ぶ)。
    /// 切替先を別の種別にしているのは、フィクスチャが全ファイルに同じ内容を入れるため。
    /// 種別も内容も同じだと読み込みが「変化なし」で終わり、完了通知が出ない。
    @Test("差分オンのままファイルを切り替えると、切替先の差分が取得される")
    func fetchesDiffForSwitchedFileWhileDiffIsOn() async {
        let other = URL(fileURLWithPath: "/mock/other.swift")
        // 差分を選べるのは「HEAD と比べられる変更がある」と git が答えたファイルだけなので、
        // 切替先も変更ありとして返す(既定の git 無しでは切替先が「変更なし」に確定する)。
        let modified = GitFileStatus(indexChange: nil, worktreeChange: .modified)
        let root = file.deletingLastPathComponent()
        let result = GitStatusResult(
            snapshot: GitStatusSnapshot(statuses: [file.path: modified, other.path: modified], indexURL: nil),
            repositoryRoot: root
        )
        let git = SidebarGitReadingStub(repositoryRoot: { _ in root }, statuses: { _, _ in result })
        let controller = makeDiffModeController(
            prefix: "DiffPendingTests.switch", result: .diff("DIFF"), extraFiles: [other], sidebarGit: git
        )
        defer { controller.close() }
        await preparePresentedMarkdown(controller)
        controller.documentPresenter.toggleDiff()
        await controller.diffRefreshTask?.value

        controller.switchFile(to: other)
        #expect(controller.store.diffContent != .diff("DIFF"))
        await settleDiffTestController(controller)

        #expect(controller.store.displayMode == .diff)
        #expect(controller.store.diffContent == .diff("DIFF"))
    }

    /// TASK-942: 左右分割の差分表示のままファイルを切り替えても、分割前のソースを描かない。
    /// 実測した順序は「切替の同期区間で差分なしに確定 → 旧ファイルを差分なしで描く → 切替先の
    /// 本文が着地して差分なしで描く → git 状態の反映を経て差分を取り直し、左右分割で描く」
    /// だった。レンダラが受け取る差分の状態が、切替から差分の着地まで途切れず未確定で
    /// あること(= 描画を見送り続けること)を、切替直後と本文着地の同期区間の両方で測る。
    @Test("差分表示のままファイルを切り替えると、差分の着地まで未確定のまま描画を見送る")
    func keepsPendingFromSwitchUntilDiffLands() async {
        let gate = BlockingGate()
        let controller = await makeSideBySideDiffController(prefix: "DiffPendingTests.flicker", gate: gate)
        defer {
            gate.open()
            controller.close()
        }
        #expect(rendererState(controller).text == "DIFF-main.swift")
        var stateAtLanding: ViewerRenderer.DiffState?
        let reloaded = controller.store.onContentReloaded
        controller.store.onContentReloaded = {
            stateAtLanding = rendererState(controller)
            reloaded?()
        }

        controller.switchFile(to: Self.switchTarget)
        #expect(rendererState(controller) == .pending)
        await controller.store.loadTask?.value
        #expect(stateAtLanding == .pending)

        gate.open()
        await settleDiffTestController(controller)
        #expect(controller.store.displayMode == .diff)
        #expect(rendererState(controller).text == "DIFF-other.swift")
    }

    /// TASK-942: 切替先の差分が本文より先に着地しても、旧ファイルの本文に重ねない。
    /// 取得は提示開始で始まるので、ファイルの読み込みより速く終わればこの順序になる。
    /// ここでは着地を store へ直接書いて順序を固定し、レンダラへ渡る状態を
    /// ビューと同じ導出(`DocumentSurfaceStack.rendererDiffState(store:layout:)`)で測る。
    @Test("切替先の差分が本文より先に着地しても、本文の着地までは未確定として渡す")
    func holdsEarlyDiffUntilContentLands() async {
        let gate = BlockingGate()
        let controller = await makeSideBySideDiffController(prefix: "DiffPendingTests.early", gate: gate)
        defer {
            gate.open()
            controller.close()
        }
        var stateAtLanding: ViewerRenderer.DiffState?
        let reloaded = controller.store.onContentReloaded
        controller.store.onContentReloaded = {
            stateAtLanding = rendererState(controller)
            reloaded?()
        }

        controller.switchFile(to: Self.switchTarget)
        controller.store.diffContent = .diff("EARLY")
        #expect(rendererState(controller) == .pending)
        await controller.store.loadTask?.value
        #expect(stateAtLanding?.text == "EARLY")
    }

    private static let switchTarget = URL(fileURLWithPath: "/mock/other.swift")

    private func rendererState(_ controller: ViewerWindowController) -> ViewerRenderer.DiffState {
        DocumentSurfaceStack.rendererDiffState(store: controller.store, layout: .sideBySide)
    }

    /// 変更のある main.swift を左右分割の差分で表示したコントローラ。切替先(`switchTarget`)の
    /// 差分の取得は `gate` が開くまで止まる。切替先は種別も内容も main.swift と同じにしてある
    /// (フィクスチャが全ファイルに同じ内容を入れる)。それでも別ファイルへの切替として本文着地の
    /// 通知が出て、差分が取り直されることをここで併せて押さえる(TASK-943)。
    private func makeSideBySideDiffController(prefix: String, gate: BlockingGate) async -> ViewerWindowController {
        let main = URL(fileURLWithPath: "/mock/main.swift")
        let other = Self.switchTarget
        let modified = GitFileStatus(indexChange: nil, worktreeChange: .modified)
        let root = main.deletingLastPathComponent()
        let result = GitStatusResult(
            snapshot: GitStatusSnapshot(statuses: [main.path: modified, other.path: modified], indexURL: nil),
            repositoryRoot: root
        )
        let preference = DiffDisplayPreference(defaults: makeIsolatedDefaults(prefix: "\(prefix).pref"))
        preference.layout = .sideBySide
        let controller = ViewerWindowControllerFixture(
            file: main, extraFiles: [other], contents: "let value = 1",
            defaults: makeIsolatedDefaults(prefix: prefix),
            diffDisplayPreference: preference,
            diffLoader: GitDiffLoader(reader: FileGatedDiffReader(gated: other, gate: gate)),
            gitFileIndex: ImmediateRootGitFileIndex(),
            sidebarGit: SidebarGitReadingStub(repositoryRoot: { _ in root }, statuses: { _, _ in result })
        ).controller
        await preparePresentedDocument(in: controller, file: main)
        controller.setDisplayMode(.source)
        controller.documentPresenter.toggleDiff()
        await controller.diffRefreshTask?.value
        return controller
    }

    private func makeDiffModeController(
        prefix: String, result: GitFileDiff, extraFiles: [URL] = [],
        sidebarGit: (any SidebarGitReading)? = nil
    ) -> ViewerWindowController {
        ViewerWindowControllerFixture(
            file: file, extraFiles: extraFiles, contents: "# note",
            defaults: makeIsolatedDefaults(prefix: prefix),
            diffDisplayPreference: DiffDisplayPreference(
                defaults: makeIsolatedDefaults(prefix: "\(prefix).pref")
            ),
            diffLoader: GitDiffLoader(reader: StubDiffReader(result: result)),
            gitFileIndex: ImmediateRootGitFileIndex(),
            sidebarGit: sidebarGit
        ).controller
    }

    /// レンダリング表示のまま提示状態を作る(presentDocument は差分表示にしてしまう)。
    /// 待ち合わせは差分系で共有する preparePresentedDocument が行う(TASK-512)。
    private func preparePresentedMarkdown(_ controller: ViewerWindowController) async {
        await preparePresentedDocument(in: controller, file: file)
        #expect(controller.store.contentState.fileType == .markdown)
    }
}
