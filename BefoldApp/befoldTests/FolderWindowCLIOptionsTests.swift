import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

/// フォルダーの窓に CLI の表示オプションが 1 回だけ当たること(TASK-945.3)。
///
/// 新しい窓は生成時に上書きを受け取る。以前は `DocumentlessWindows.openFolder` が生成後に
/// `ViewerDisplayOptionsApplier` でもう一度当てており、`--sort` の一覧を 2 回取っていた。
@Suite
@MainActor
struct FolderWindowCLIOptionsTests {
    @Test("新しいフォルダーの窓は --sort 付きでも一覧を 1 回だけ取る", testTimeLimit())
    func newFolderWindowListsOnce() throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let fixture = MockedViewerWindowManager(files: [], directories: [tmp.url])
        defer { fixture.closeAll() }

        let folderWindow = fixture.manager.documentless.openFolder(
            tmp.url, options: CLIOpenOptions(sortOrder: .alphabetical), disposition: .currentTab, relativeTo: nil
        )
        defer { folderWindow.close() }

        #expect(folderWindow.sidebar.listingRequestCount == 1)
        #expect(folderWindow.fileListModel.display.sortOrder == .alphabetical)
    }

    @Test("新しいフォルダーの窓に --compare が当たる", testTimeLimit())
    func newFolderWindowAppliesComparisonTarget() throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let fixture = MockedViewerWindowManager(files: [], directories: [tmp.url])
        defer { fixture.closeAll() }

        let folderWindow = fixture.manager.documentless.openFolder(
            tmp.url, options: CLIOpenOptions(comparisonTarget: .head), disposition: .currentTab, relativeTo: nil
        )
        defer { folderWindow.close() }

        #expect(folderWindow.store.comparisonTarget == .head)
    }
}
