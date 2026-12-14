@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// レビュー表示(ツリー × 変更のみ)で変更ファイルの祖先フォルダーを自動展開する規則(TASK-637)。
///
/// 展開集合は `expandFolder` の時点で書かれる(子リストの着地を待たない)ので、
/// 検証は `expandedFolderKeys` を直接見る。
@Suite
@MainActor
struct SidebarNavigatorReviewExpansionTests {
    static let home = FileManager.default.temporaryDirectory
    private nonisolated static let modified = GitFileStatus(indexChange: nil, worktreeChange: .modified)

    /// テストごとの窓と、差し替え可能な git 状態。
    /// `home` / `Fixture` / `makeFixture` / `settle` は `+PathForm` の extension からも使うため internal。
    struct Fixture {
        let navigator: SidebarNavigator
        let host: SidebarNavigatorStubHost
        let base: URL
        let statuses: LockedBox<[String: GitFileStatus]>

        func key(_ relative: String) -> String {
            base.appendingPathComponent(relative).normalizedPathKey
        }
    }

    func makeFixture(
        _ name: String,
        layoutMode: SidebarLayoutMode,
        changedFilesOnly: Bool,
        changedFiles: [String],
        listingGate: AsyncGate? = nil,
        gatedFolder: String = "b",
        base givenBase: URL? = nil
    ) -> Fixture {
        let prefix = "SidebarNavigatorReviewExpansionTests-\(name)"
        let base = givenBase ?? Self.home.appendingPathComponent(prefix)
        let preference = SidebarDisplayDefaults(storage: InMemoryKeyValueStorage())
        preference.record {
            $0.layoutMode = layoutMode
            $0.showChangedFilesOnly = changedFilesOnly
        }
        let gated = gatedFolder.isEmpty ? base : base.appendingPathComponent(gatedFolder)
        let statuses = LockedBox(Dictionary(uniqueKeysWithValues: changedFiles.map {
            (base.appendingPathComponent($0).normalizedPathKey, Self.modified)
        }))
        let navigator = SidebarNavigator(
            currentDirectory: base,
            entries: [],
            selection: nil,
            home: FileManager.default.temporaryDirectory,
            displayDefaults: preference.binding(),
            directoryLister: { directory, _, _ in
                // `gatedFolder`(既定は `b`、空ならルート)の列挙だけをテストが解放するまで
                // 止める(移動中・一覧の着地前の経路を再現する)。
                if directory.normalizedPathKey == gated.normalizedPathKey { await listingGate?.wait() }
                return DirectoryListing(rootChildren: [
                    FileListEntry(url: directory.appendingPathComponent("a"), kind: .folder),
                    FileListEntry(url: directory.appendingPathComponent("b"), kind: .folder),
                ])
            },
            // `gone` はディスクに無いフォルダーの代役。列挙失敗(nil)を返す。
            // それ以外は `x.md` を 1 件返す(配下の行の URL の形を見るため)。
            childrenLister: { url, _, _ in
                url.lastPathComponent == "gone" ? nil : [.init(url: url.appendingPathComponent("x.md"), kind: .file)]
            },
            git: SidebarGitReadingStub(
                repositoryRoot: { _ in base },
                statuses: { _, _ in
                    GitStatusResult(
                        snapshot: GitStatusSnapshot(statuses: statuses.get(), indexURL: nil),
                        repositoryRoot: base
                    )
                }
            ),
            gitIndexHub: GitIndexWatchHub(makeWatcher: { url, onChange in RecordingWatcher(path: url, fire: onChange) })
        )
        let host = SidebarNavigatorStubHost(currentFileURL: base.appendingPathComponent("a.md"))
        navigator.attach(to: host)
        return Fixture(navigator: navigator, host: host, base: base, statuses: statuses)
    }

    func settle(_ navigator: SidebarNavigator) async {
        await navigator.awaitSettled()
    }

    @Test(
        "変更のみ→ツリー／ツリー→変更のみのどちらの順で入っても、同じ祖先フォルダーが展開される",
        arguments: [SidebarDisplayChange.toggleLayoutMode, .toggleChangedFilesOnly]
    )
    func bothOrdersRevealSameFolders(lastToggle: SidebarDisplayChange) async {
        let entersByTree = lastToggle == .toggleLayoutMode
        let fixture = makeFixture(
            entersByTree ? "order-tree-last" : "order-changed-last",
            layoutMode: entersByTree ? .drillDown : .tree,
            changedFilesOnly: entersByTree,
            changedFiles: ["a/deep/x.md", "b/y.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)
        #expect(fixture.navigator.expandedFolderKeys.isEmpty)

        fixture.navigator.applyDisplayChange(lastToggle)
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys
            == [fixture.key("a"), fixture.key("a/deep"), fixture.key("b")])
    }

    @Test("入る前から開いていたフォルダーは閉じられない（和集合）")
    func keepsExistingExpansion() async {
        let fixture = makeFixture(
            "union", layoutMode: .tree, changedFilesOnly: false, changedFiles: ["a/x.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)
        fixture.navigator.expandFolder(fixture.key("b"), at: fixture.base.appendingPathComponent("b"))

        fixture.navigator.applyDisplayChange(.toggleChangedFilesOnly)
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a"), fixture.key("b")])
    }

    @Test("閉じたフォルダーは git 更新で開き直らず、新しく変更を持つフォルダーだけが開く")
    func gitUpdateRevealsOnlyNewlyChangedFolders() async {
        let fixture = makeFixture(
            "git-update", layoutMode: .tree, changedFilesOnly: true, changedFiles: ["a/x.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)
        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a")])
        fixture.navigator.collapseFolder(fixture.key("a"))

        fixture.statuses.update { $0[fixture.key("b/y.md")] = Self.modified }
        fixture.navigator.refreshGitStatuses()
        await settle(fixture.navigator)
        // フォーカス復帰と同じ取り直しでも開き直らない。
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("b")])
    }

    @Test("削除しかないフォルダーは展開されず、消えたパスのキーが展開集合に残らない")
    func deletionOnlyFolderIsNotRevealed() async {
        let fixture = makeFixture(
            "deleted", layoutMode: .tree, changedFilesOnly: true, changedFiles: ["a/x.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.statuses.update { $0[fixture.key("gone/y.md")] = GitFileStatus(indexChange: .deleted) }

        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a")])
        #expect(fixture.navigator.expandedFolderURLs[fixture.key("gone")] == nil)
    }

    @Test("レビュー表示中に別のフォルダーへ移動すると、移動先で同じ規則が適用される")
    func movingReappliesRule() async {
        let fixture = makeFixture(
            "move", layoutMode: .tree, changedFilesOnly: true, changedFiles: ["a/x.md", "b/c/y.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)

        fixture.navigator.navigateToFolder(fixture.base.appendingPathComponent("b"), presentingFolder: { _ in })
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("b/c")])
    }

    @Test("展開を捨てた後に同じ git 状態で一覧が着地しても、変更フォルダーが再び開く")
    func discardedExpansionIsRevealedAgainWithSameStatus() async {
        let fixture = makeFixture(
            "discard", layoutMode: .tree, changedFilesOnly: true, changedFiles: ["a/x.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)
        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a")])

        // 同じディレクトリへの移動は展開を捨てる(git 状態は変わらない)。
        fixture.navigator.navigateToFolder(fixture.base, presentingFolder: { _ in })
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a")])
    }

    @Test("移動中に変更のみを ON にしても、移動先は着地した git 状態だけで開く")
    func moveInFlightRevealsOnlyFromLandedStatus() async {
        let gate = AsyncGate()
        let fixture = makeFixture(
            "move-in-flight", layoutMode: .tree, changedFilesOnly: false,
            changedFiles: ["b/c/y.md"], listingGate: gate
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)
        // 移動中に git 状態が変わる: b/c は clean に戻り、b/d に変更が出る。
        fixture.statuses.update { $0 = [fixture.key("b/d/z.md"): Self.modified] }

        fixture.navigator.navigateToFolder(fixture.base.appendingPathComponent("b"), presentingFolder: { _ in })
        // 一覧はまだ着地していない(currentDirectory だけが b へ進んでいる)。
        fixture.navigator.applyDisplayChange(.toggleChangedFilesOnly)
        await fixture.navigator.pendingGitStatusTask?.value
        gate.open()
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("b/d")])
    }

    @Test("ルートの一覧の着地前に git 状態と変更のみ ON が揃っても展開せず、着地で開く")
    func revealWaitsForRootListing() async {
        let gate = AsyncGate()
        let fixture = makeFixture(
            "before-listing", layoutMode: .tree, changedFilesOnly: false,
            changedFiles: ["a/x.md"], listingGate: gate, gatedFolder: ""
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        fixture.navigator.applyDisplayChange(.toggleChangedFilesOnly)
        await fixture.navigator.pendingGitStatusTask?.value
        #expect(fixture.navigator.fileListModel.gitStatus != nil)

        // 展開を始めると子リストの着地が空の一覧で `setEntries` を走らせる(TASK-650)。
        #expect(fixture.navigator.expandedFolderKeys.isEmpty)
        #expect(!fixture.navigator.fileListModel.hasLoadedEntries)

        gate.open()
        await settle(fixture.navigator)
        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a")])
    }

    @Test("解除しても展開は残り、ツリーへ戻すと残った展開に和集合で再適用される")
    func leavingKeepsExpansionAndReenteringUnions() async {
        let fixture = makeFixture(
            "leave", layoutMode: .tree, changedFilesOnly: true, changedFiles: ["a/x.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)

        fixture.navigator.applyDisplayChange(.toggleChangedFilesOnly)
        await settle(fixture.navigator)
        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a")])

        fixture.navigator.collapseFolder(fixture.key("a"))
        fixture.navigator.expandFolder(fixture.key("b"), at: fixture.base.appendingPathComponent("b"))
        fixture.navigator.applyDisplayChange(.toggleChangedFilesOnly)
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a"), fixture.key("b")])
    }

    @Test("ツリーを外しても展開は残り、ツリーへ戻すと閉じていた変更フォルダーが再び開く")
    func leavingTreeKeepsExpansionAndReenteringReapplies() async {
        let fixture = makeFixture(
            "leave-tree", layoutMode: .tree, changedFilesOnly: true, changedFiles: ["a/x.md"]
        )
        defer { withExtendedLifetime(fixture.host) {} }
        fixture.navigator.refreshFileList()
        await settle(fixture.navigator)
        fixture.navigator.collapseFolder(fixture.key("a"))
        fixture.navigator.expandFolder(fixture.key("b"), at: fixture.base.appendingPathComponent("b"))

        fixture.navigator.applyDisplayChange(.toggleLayoutMode)
        await settle(fixture.navigator)
        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("b")])

        fixture.navigator.applyDisplayChange(.toggleLayoutMode)
        await settle(fixture.navigator)

        #expect(fixture.navigator.expandedFolderKeys == [fixture.key("a"), fixture.key("b")])
    }

    /// 購読者は presenter の 1 者(TASK-641)。組み立て側などから上書きすると presenter の
    /// クロージャが黙って外れ、git 更新時の展開が止まる。上書きは precondition で止まること(release 構成でも。TASK-647)。
    @Test("presenter が繋いだ onGitStatusChange を上書きすると実行時に止まる")
    func overwritingGitStatusSubscriberTraps() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let navigator = SidebarNavigator(
                    currentDirectory: URL(fileURLWithPath: "/tmp", isDirectory: true),
                    entries: [], selection: nil,
                    home: FileManager.default.temporaryDirectory,
                    displayDefaults: SidebarDisplayDefaults(
                        storage: InMemoryKeyValueStorage()
                    ).binding(),
                    directoryLister: { _, _, _ in .empty },
                    git: SidebarGitReadingStub(repositoryRoot: { _ in nil }),
                    gitIndexHub: GitIndexWatchHub()
                )
                navigator.fileListModel.onGitStatusChange = {}
            }
        }
    }
}
