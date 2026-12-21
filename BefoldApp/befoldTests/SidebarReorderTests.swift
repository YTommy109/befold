@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 並び順の変更は、手元の行を並べ替えて先に見せ、その後で一覧を取り直す。
///
/// 並べ替えの結果が列挙の結果と食い違うと、取り直しが着地した時点で行が動いて見える。
/// 逆に取り直しを省くと、フォルダーは監視していないのでディスク側の変更を拾えなくなる。
@Suite
@MainActor
struct SidebarReorderTests {
    private nonisolated static let base = FileManager.default.temporaryDirectory
        .appendingPathComponent("SidebarReorderTests", isDirectory: true)

    private nonisolated static func file(_ name: String, in directory: URL = base) -> FileListEntry {
        FileListEntry(url: directory.appendingPathComponent(name), kind: .file)
    }

    private nonisolated static func folder(_ name: String, in directory: URL = base) -> FileListEntry {
        FileListEntry(url: directory.appendingPathComponent(name, isDirectory: true), kind: .folder)
    }

    private func makeNavigator(
        layout: SidebarLayoutMode = .drillDown,
        lister: @escaping @Sendable (URL, befold.SortOrder, Bool) async -> DirectoryListing,
        children: @escaping @Sendable (URL, befold.SortOrder, Bool) async -> [FileListEntry]? = { _, _, _ in [] }
    ) -> (SidebarNavigator, SidebarNavigatorStubHost) {
        let preference = SidebarDisplayDefaults(storage: InMemoryKeyValueStorage())
        preference.record { $0.layoutMode = layout }
        let navigator = SidebarNavigator(
            currentDirectory: Self.base, entries: [], selection: nil,
            home: FileManager.default.temporaryDirectory, displayDefaults: preference.binding(),
            directoryLister: lister, childrenLister: children,
            git: SidebarGitReadingStub(repositoryRoot: { _ in nil }), gitIndexHub: GitIndexWatchHub()
        )
        let host = SidebarNavigatorStubHost(currentFileURL: Self.base.appendingPathComponent("b.txt"))
        navigator.attach(to: host)
        return (navigator, host)
    }

    private func names(_ navigator: SidebarNavigator) -> [String] {
        navigator.fileListModel.entries.map(\.url.lastPathComponent)
    }

    @Test("並べ替えた行は、その並び順で列挙し直した行と一致する")
    func reorderMatchesEnumeration() throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let manager = FileManager.default
        for name in ["file2.txt", "file10.txt", "Äpfel.md", "zeta.txt", "日本語.md", "apple.txt"] {
            try Data().write(to: tmp.url.appendingPathComponent(name))
        }
        for name in ["file3", "Beta", "資料", "aaa"] {
            try manager.createDirectory(at: tmp.url.appendingPathComponent(name), withIntermediateDirectories: false)
        }
        try manager.createSymbolicLink(
            at: tmp.url.appendingPathComponent("link"), withDestinationURL: tmp.url.appendingPathComponent("Beta")
        )
        let foldersFirst = DirectoryLister.listing(in: tmp.url, sortOrder: .foldersFirst)
        let alphabetical = DirectoryLister.listing(in: tmp.url, sortOrder: .alphabetical)
        #expect(foldersFirst.rootChildren.count == 11)
        #expect(foldersFirst != alphabetical)

        #expect(foldersFirst.reordered(by: .alphabetical) == alphabetical)
        #expect(alphabetical.reordered(by: .foldersFirst) == foldersFirst)
        #expect(alphabetical.reordered(by: .alphabetical) == alphabetical)
    }

    @Test("列挙に載らない開いている文書は、並べ替えても末尾に残る")
    func appendedOpenFileStaysLast() {
        let listed = DirectoryListing(rootChildren: [Self.folder("m"), Self.folder("z"), Self.file("b.txt")])
            .appendingOpenFile(Self.base.appendingPathComponent("a.hidden"), in: Self.base)

        let alphabetical = listed.reordered(by: .alphabetical)
        #expect(alphabetical.rootChildren.map(\.url.lastPathComponent) == ["b.txt", "m", "z", "a.hidden"])
        #expect(alphabetical.reordered(by: .foldersFirst) == listed)
    }

    @Test("並び順の変更は列挙を待たずに反映し、取り直しで増えたファイルも拾う")
    func reordersBeforeListingLands() async {
        let gate = AsyncGate()
        let (navigator, host) = makeNavigator(lister: { _, order, _ in
            guard order == .alphabetical else {
                return DirectoryListing(rootChildren: [Self.folder("m"), Self.file("b.txt"), Self.file("z.txt")])
            }
            await gate.wait()
            return DirectoryListing(
                rootChildren: [Self.file("b.txt"), Self.file("c.txt"), Self.folder("m"), Self.file("z.txt")]
            )
        })
        defer { withExtendedLifetime(host) {} }
        navigator.refreshFileList()
        await navigator.awaitSettled()

        navigator.applyDisplayChange(.setSortOrder(.alphabetical))
        #expect(names(navigator) == ["b.txt", "m", "z.txt"])
        #expect(navigator.lastListing.rootChildren == navigator.fileListModel.entries)

        gate.open()
        await navigator.awaitSettled()
        #expect(names(navigator) == ["b.txt", "c.txt", "m", "z.txt"])
    }

    @Test("展開したフォルダーの中身も、ルートと同時に並べ替える")
    func reordersExpandedChildren() async {
        let gate = AsyncGate()
        let parent = Self.folder("m")
        let (navigator, host) = makeNavigator(layout: .tree, lister: { _, order, _ in
            if order == .alphabetical { await gate.wait() }
            return DirectoryListing(rootChildren: [parent, Self.file("b.txt")]).reordered(by: order)
        }, children: { url, order, _ in
            if order == .alphabetical { await gate.wait() }
            return DirectoryLister.reordered([Self.folder("y", in: url), Self.file("x.txt", in: url)], by: order)
        })
        defer { withExtendedLifetime(host) {} }
        navigator.refreshFileList()
        await navigator.awaitSettled()
        navigator.expandFolder(parent.pathKey, at: parent.url)
        await navigator.awaitSettled()
        #expect(names(navigator) == ["m", "y", "x.txt", "b.txt"])

        navigator.applyDisplayChange(.setSortOrder(.alphabetical))
        #expect(names(navigator) == ["b.txt", "m", "x.txt", "y"])
        gate.open()
        await navigator.awaitSettled()
        #expect(names(navigator) == ["b.txt", "m", "x.txt", "y"])
    }

    @Test("一覧が届く前と移動中は、手元の行を並べ替えない")
    func skipsReorderWithoutCurrentListing() async {
        let gate = AsyncGate()
        let other = Self.base.appendingPathComponent("other", isDirectory: true)
        let (navigator, host) = makeNavigator(lister: { url, _, _ in
            if url.lastPathComponent == "other" { await gate.wait() }
            return DirectoryListing(rootChildren: [Self.folder("m"), Self.file("b.txt")])
        })
        defer { withExtendedLifetime(host) {} }

        navigator.applyDisplayChange(.setSortOrder(.alphabetical))
        #expect(!navigator.fileListModel.hasLoadedEntries)
        await navigator.awaitSettled()

        navigator.navigateToFolder(other, presentingFolder: { _ in })
        navigator.applyDisplayChange(.setSortOrder(.foldersFirst))
        #expect(names(navigator) == ["m", "b.txt"])
        #expect(navigator.fileListModel.entriesDirectory == Self.base)
        gate.open()
        await navigator.awaitSettled()
    }
}
