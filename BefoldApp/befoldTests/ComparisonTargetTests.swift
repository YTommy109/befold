import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 差分の比較基準(TASK-353.2)のうち、窓をまたがない単体の保証。
/// 窓ごとの独立は `ViewerWindowManagerDiffTests`、取得の合流・キャッシュは
/// `GitDiffLoaderTests` / `GitStatusStoreTests` が持つ。
@MainActor
struct ComparisonTargetTests {
    private let file = URL(fileURLWithPath: "/mock/note.swift")

    private func resolution(
        branch: String? = "main", differs: Bool = false
    ) -> GitComparisonResolution {
        GitComparisonResolution(baseID: "abc", baseBranch: branch, parentDiffersFromDefault: differs, degraded: false)
    }

    /// 基準を変えた瞬間に旧基準の取得が着地しても、その本文は書き戻されない。
    /// 着地時の照合(`store.comparisonTarget == 取得時の target`)を外すと、URL もモードも
    /// 一致したまま旧基準の差分が新しいラベルの下に出る。
    @Test("基準を変えた後に旧基準の差分が着地しても書き戻さない", testTimeLimit())
    func oldTargetDiffDoesNotLand() async {
        let gate = BlockingGate()
        defer { gate.open() }
        let controller = ViewerWindowControllerFixture(
            file: file, contents: "let a = 1",
            storage: InMemoryKeyValueStorage(),
            diffDisplayPreference: DiffDisplayPreference(
                storage: InMemoryKeyValueStorage()
            ),
            diffLoader: GitDiffLoader(reader: TargetEchoDiffReader(held: .parentBranch, gate: gate)),
            gitFileIndex: ImmediateRootGitFileIndex()
        ).controller
        defer { controller.close() }
        controller.fileListModel.setEntries(
            [FileListEntry(url: file, kind: .file)],
            for: controller.fileListModel.entriesDirectory,
            didFailEnumeration: false
        )
        controller.fileListModel.selection = file
        controller.store.displayMode = .diff
        controller.refreshDiff()
        let oldFetch = controller.diffRefreshTask
        #expect(controller.store.diffContent == .pending)

        controller.fileListDidRequestComparisonTarget(.head)
        // 基準を変えた時点で、旧基準の差分(確定済みでも)は未確定へ落ちる。
        #expect(controller.store.diffContent == .pending)
        gate.open()
        await oldFetch?.value

        #expect(controller.store.diffContent != .diff("DIFF-parentBranch"))
    }

    @Test("新しい窓の基準は常に「このブランチの変更」")
    func newWindowStartsFromParentBranch() {
        #expect(ViewerStore(lineNumbers: lineNumbersBinding(), contentState: ViewerContentState())
            .comparisonTarget == .parentBranch)
    }

    @Test("スタック全体の変更は親ブランチがデフォルトと異なるときだけ選べる")
    func stackTargetAppearsOnlyWhenParentDiffers() {
        let same = ComparisonTargetPresentation.selectableTargets(
            current: .parentBranch, resolution: resolution(differs: false)
        )
        let stacked = ComparisonTargetPresentation.selectableTargets(
            current: .parentBranch, resolution: resolution(differs: true)
        )

        #expect(same == [.parentBranch, .head])
        #expect(stacked == [.parentBranch, .defaultBranch, .head])
        #expect(
            ComparisonTargetPresentation.selectableTargets(current: .parentBranch, resolution: nil)
                == [.parentBranch, .head]
        )
    }

    /// 窓の基準は別リポジトリへ移っても戻らない。現在の基準が選択肢から落ちると、
    /// サイドバーは選択無し・メニューは項目ごと消える(TASK-680)。
    @Test("現在の基準は解決結果によらず必ず選択肢に含まれる", arguments: GitComparisonTarget.allCases)
    func currentTargetIsAlwaysSelectable(current: GitComparisonTarget) {
        for resolution in [resolution(differs: false), resolution(differs: true), nil] {
            #expect(
                ComparisonTargetPresentation.selectableTargets(current: current, resolution: resolution)
                    .contains(current)
            )
        }
    }
}
