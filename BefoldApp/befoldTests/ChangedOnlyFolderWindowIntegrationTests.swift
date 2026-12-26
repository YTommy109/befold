import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// `befold --changed-only <フォルダー>` を、実 git リポジトリと本番の開く経路で通す(TASK-968)。
@Suite
@MainActor
struct ChangedOnlyFolderWindowIntegrationTests {
    private static let changedOnly = CLIOpenOptions(showChangedFilesOnly: true)

    private func makeManager(layoutMode: SidebarLayoutMode = .drillDown) -> ViewerWindowManager {
        let storage = InMemoryKeyValueStorage()
        let defaults = SidebarDisplayDefaults(storage: storage)
        defaults.record { $0.layoutMode = layoutMode }
        let index = GitCommandFileIndex()
        let manager = ViewerWindowManager(
            sessionStore: SessionStore(storage: storage),
            recentDocumentsStore: RecentDocumentsStore(storage: storage, noteSystemRecent: { _ in }),
            shared: makeViewerWindowDependencies(storage: storage, displayDefaults: defaults),
            windowFrame: WindowFrameStore(storage: storage),
            makeContentView: placeholderViewerContent,
            gitFileIndex: index,
            recentRepositoriesStore: RecentRepositoriesStore(storage: storage)
        )
        manager.gitStatusStore = GitStatusStore(
            reader: GitStatusReader(), resolveRepositoryRoot: { index.repositoryRoot(forDirectoryAt: $0) }
        )
        return manager
    }

    /// changed.md と nested/inner.md だけが変更済みのリポジトリ。
    private func makeRepository() async throws -> TempDir {
        let temp = try TempDir()
        try await GitTestRepo.offMainActor {
            GitTestRepo.initRepository(at: temp.url)
            for path in ["changed.md", "clean.md", "nested/inner.md", "quiet/inner.md"] {
                _ = try temp.file(atPath: path, contents: "print(1)")
            }
            GitTestRepo.commitAll(in: temp.url)
            try GitTestRepo.modifyWithoutStaging("changed.md", in: temp.url)
            try GitTestRepo.modifyWithoutStaging("nested/inner.md", in: temp.url)
        }
        return temp
    }

    private func open(
        _ url: URL, _ options: CLIOpenOptions, in manager: ViewerWindowManager
    ) async -> ViewerWindowController {
        let controller = manager.documentless.openFolder(
            url, options: options, disposition: .currentTab, relativeTo: nil
        )
        await controller.sidebar.awaitSettled()
        return controller
    }

    private func names(_ controller: ViewerWindowController) -> Set<String> {
        Set(controller.fileListModel.visibleEntries.map(\.url.lastPathComponent))
    }

    @Test("新しいフォルダーの窓が、変更のあるファイルだけで開く", testTimeLimit())
    func newWindowShowsOnlyChanges() async throws {
        let temp = try await makeRepository()
        defer { withExtendedLifetime(temp) {} }
        let manager = makeManager()
        defer { manager.controllers.forEach { $0.close() } }

        let window = await open(temp.url, Self.changedOnly, in: manager)

        #expect(names(window) == ["changed.md", "nested"])
    }

    /// 開いた後に増えた変更も出る(git の状態を取り直している)こと、`--no-changed-only` で戻ることも見る。
    @Test("開いているフォルダーの窓も絞り込まれ、--no-changed-only で全件へ戻る", testTimeLimit())
    func existingWindowFollowsBothFlags() async throws {
        let temp = try await makeRepository()
        defer { withExtendedLifetime(temp) {} }
        let manager = makeManager()
        defer { manager.controllers.forEach { $0.close() } }
        let window = await open(temp.url, CLIOpenOptions(), in: manager)
        #expect(names(window) == ["changed.md", "clean.md", "nested", "quiet"])
        try await GitTestRepo.offMainActor { try GitTestRepo.modifyWithoutStaging("clean.md", in: temp.url) }

        let filtered = await open(temp.url, Self.changedOnly, in: manager)
        #expect(filtered === window)
        #expect(names(window) == ["changed.md", "clean.md", "nested"])

        _ = await open(temp.url, CLIOpenOptions(showChangedFilesOnly: false), in: manager)
        #expect(names(window) == ["changed.md", "clean.md", "nested", "quiet"])
    }

    @Test("ツリー表示の開いている窓では、変更を含むフォルダーが開く", testTimeLimit())
    func existingTreeWindowRevealsChangedFolders() async throws {
        let temp = try await makeRepository()
        defer { withExtendedLifetime(temp) {} }
        let manager = makeManager(layoutMode: .tree)
        defer { manager.controllers.forEach { $0.close() } }
        let window = await open(temp.url, CLIOpenOptions(), in: manager)
        #expect(window.sidebar.expandedFolderKeys.isEmpty)

        _ = await open(temp.url, Self.changedOnly, in: manager)

        #expect(window.sidebar.expandedFolderKeys == [temp.url.appendingPathComponent("nested").normalizedPathKey])
    }

    /// 決めた振る舞い: 絞り込みは働かず全件が並ぶ(GUI で絞り込んだまま管理外へ移ったときと同じ)。
    /// 窓の値は残るので、その窓でリポジトリへ移れば絞り込まれる。
    @Test("git 管理外のフォルダーでは全件が並び、窓の値は残る", testTimeLimit())
    func outsideRepositoryShowsEverything() async throws {
        let temp = try TempDir()
        defer { withExtendedLifetime(temp) {} }
        _ = try temp.file(named: "a.md", contents: "# a")
        let manager = makeManager()
        defer { manager.controllers.forEach { $0.close() } }

        let window = await open(temp.url, Self.changedOnly, in: manager)

        #expect(names(window) == ["a.md"])
        #expect(window.fileListModel.display.showChangedFilesOnly)
        #expect(!window.fileListModel.pathBase.canFilterChangedFiles)
    }
}
