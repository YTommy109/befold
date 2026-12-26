import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// `--compare` は、サイドバーの git の状態を取る前に当たっていること(TASK-968)。
///
/// 別の基準で取った状態は反映時に捨てられる。先に取ると、`--changed-only` の一覧だけが状態なしで
/// 着地し、絞り込む前の全件が見える。
@Suite
@MainActor
struct CLIComparisonTargetOrderTests {
    private final class RecordingGit: SidebarGitReading {
        private(set) var targets: [GitComparisonTarget] = []

        func reset() {
            targets = []
        }

        func repositoryRootLookup(forDirectoryAt _: URL) async -> GitRootLookup {
            .notARepository
        }

        func statuses(
            forDirectoryAt _: URL, target: GitComparisonTarget, policy _: GitStatusRefreshPolicy
        ) async -> GitStatusResult {
            targets.append(target)
            return .empty
        }
    }

    private static let options = CLIOpenOptions(showChangedFilesOnly: true, comparisonTarget: .head)

    private func makeFixture(
        _ git: RecordingGit,
        _ folder: URL,
        _ options: CLIOpenOptions
    ) -> ViewerWindowControllerFixture {
        ViewerWindowControllerFixture(
            file: folder.appendingPathComponent("a.md"), opening: .folder(folder),
            cliOverrides: CLIDisplayOverrides(options), sidebarGit: git
        )
    }

    @Test("新しい窓は、最初から指定の基準で 1 回だけ取る", testTimeLimit())
    func newWindowReadsOnlyRequestedTarget() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let git = RecordingGit()
        let fixture = makeFixture(git, tmp.url, Self.options)
        defer { fixture.close() }

        await fixture.controller.sidebar.awaitSettled()

        #expect(git.targets == [.head])
    }

    @Test("開いている窓でも、指定の基準でだけ取り直す", testTimeLimit())
    func existingWindowReadsOnlyRequestedTarget() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let git = RecordingGit()
        let fixture = makeFixture(git, tmp.url, CLIOpenOptions())
        defer { fixture.close() }
        await fixture.controller.sidebar.awaitSettled()
        git.reset()

        ViewerDisplayOptionsApplier.apply(Self.options, to: fixture.controller, forceSidebarVisible: true)
        await fixture.controller.sidebar.awaitSettled()

        #expect(!git.targets.isEmpty)
        #expect(git.targets.allSatisfy { $0 == .head })
    }
}
