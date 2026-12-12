import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Testing

/// URL 解決は実ファイルシステムを通し、文書の読み込みと監視は差し替える。
@Suite
@MainActor
struct DocumentTabOpeningIntegrationTests {
    @Test("複数文書を順序どおり開き、最初を選択する", testTimeLimit(), arguments: [false, true])
    func opensOrderedTabs(replacingBlank: Bool) async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let files = try ["original.md", "first.md", "second.csv", "third.svg"].map {
            try tmp.file(named: $0, contents: "fixture")
        }
        let fixture = MockedViewerWindowManager(files: files)
        defer { fixture.closeAll() }
        let original = try #require(fixture.manager.openViewer(for: files[0])?.window)
        let blank = replacingBlank ? fixture.manager.documentless.open(relativeTo: original) : nil
        defer { blank?.close() }
        let source = blank?.window ?? original
        let opener = DocumentOpener(windowManager: fixture.manager, activeViewer: { nil })

        await opener.openInTabs(Array(files.dropFirst()), relativeTo: source).value

        #expect(original.tabGroup?.windows.compactMap(ViewerTabGrouping.viewerPath) == files.map(\.normalizedPathKey))
        let selected = try #require(original.tabGroup?.selectedWindow)
        #expect(ViewerTabGrouping.viewerPath(of: selected) == files[1].normalizedPathKey)
        #expect(fixture.manager.allControllers.count == files.count)
        #expect(fixture.manager.documentless.controllers.isEmpty)
    }

    @Test("対応拡張子を持つフォルダーを文書として開かない", testTimeLimit())
    func directoryDoesNotConsumeBlank() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let nested = try tmp.file(atPath: "folder.md/inside.md", contents: "fixture")
        let folder = nested.deletingLastPathComponent()
        let fixture = MockedViewerWindowManager(files: [nested], directories: [folder])
        defer { fixture.closeAll() }
        let blank = fixture.manager.documentless.open(relativeTo: nil)
        defer { blank.close() }
        let window = try #require(blank.window)
        let opener = DocumentOpener(windowManager: fixture.manager, activeViewer: { nil })

        await opener.openInTabs([folder], relativeTo: window).value

        #expect(fixture.manager.controllers.isEmpty)
        #expect(fixture.manager.documentless.controllers.count == 1)
    }

    @Test("UI の経路は手前の空タブの中で開く", testTimeLimit())
    func uiRouteOpensInActiveBlank() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let origin = try tmp.file(named: "origin.md", contents: "fixture")
        let chosen = try tmp.file(named: "chosen.md", contents: "fixture")
        let fixture = MockedViewerWindowManager(files: [origin, chosen])
        defer { fixture.closeAll() }
        let source = try #require(fixture.manager.openViewer(for: origin)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        let opener = DocumentOpener(windowManager: fixture.manager, activeViewer: { blank })

        await opener.openViewer(for: chosen).value

        #expect(blank.fileURL?.normalizedPathKey == chosen.normalizedPathKey)
        let blankWindow = try #require(blank.window)
        #expect(source.tabGroup?.windows == [source, blankWindow])
    }

    @Test("Finder と CLI の経路は空タブを使わない", testTimeLimit())
    func externalRouteKeepsBlank() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let origin = try tmp.file(named: "origin.md", contents: "fixture")
        let chosen = try tmp.file(named: "chosen.md", contents: "fixture")
        let fixture = MockedViewerWindowManager(files: [origin, chosen])
        defer { fixture.closeAll() }
        let source = try #require(fixture.manager.openViewer(for: origin)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        let opener = DocumentOpener(windowManager: fixture.manager, activeViewer: { blank })

        opener.openSequentially([chosen])
        await waitForDeliveryOnMainActor { fixture.manager.controllers[chosen.normalizedPathKey] != nil }

        #expect(blank.fileURL == nil)
    }

    @Test("空タブのサイドバーは起点の窓のフォルダから始まる")
    func blankTabSidebarStartsAtSourceFolder() throws {
        let origin = URL(fileURLWithPath: "/mock/folder/origin.md")
        let fixture = MockedViewerWindowManager(files: [origin])
        defer { fixture.closeAll() }
        let source = try #require(fixture.manager.openViewer(for: origin)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        let folder = origin.deletingLastPathComponent().normalizedPathKey

        #expect(blank.fileListModel.currentDirectory.normalizedPathKey == folder)
    }

    /// Open Recent とブックマークは、手前のタブの種類に関わらず既存の窓を前面に出す(TASK-916)。
    /// Quick Open は手前のタブで開く規則なので、別の窓で開いていても空タブの中で開く。
    @Test("別の窓で開いているファイルは、記憶済みのリストからなら既存の窓を出し、Quick Open なら空タブの中で開く", testTimeLimit(), arguments: [true, false])
    func fileOpenElsewhereFollowsRoute(fromRecent: Bool) async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let origin = try tmp.file(named: "origin.md", contents: "fixture")
        let elsewhere = try tmp.file(named: "elsewhere.md", contents: "fixture")
        let fixture = MockedViewerWindowManager(files: [origin, elsewhere])
        defer { fixture.closeAll() }
        let other = try #require(fixture.manager.openViewer(for: elsewhere, disposition: .newWindow)?.window)
        let source = try #require(fixture.manager.openViewer(for: origin, disposition: .newWindow)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        let opener = DocumentOpener(windowManager: fixture.manager, activeViewer: { blank })

        let opening = fromRecent ? opener.openViewer(for: elsewhere) : opener.openInActiveTab(elsewhere)
        await opening.value

        let copies = fixture.manager.controllers[elsewhere.normalizedPathKey]?.count
        #expect(copies == (fromRecent ? 1 : 2))
        #expect((blank.fileURL == nil) == fromRecent)
        withExtendedLifetime(other) {}
    }

    /// 1 回目が空タブに文書を入れた後、2 回目は既に開いている窓を前面に出す。起点の文書の有無で
    /// 新しいタブへ読み替える判定より先に既存の窓を出す判定が効かないと、重複したタブが開く。
    @Test("空タブで同じ項目を続けて選んでも、重複した窓やタブが開かない", testTimeLimit())
    func repeatedRecentOpenDoesNotDuplicate() async throws {
        let tmp = try TempDir()
        defer { withExtendedLifetime(tmp) {} }
        let origin = try tmp.file(named: "origin.md", contents: "fixture")
        let chosen = try tmp.file(named: "chosen.md", contents: "fixture")
        let fixture = MockedViewerWindowManager(files: [origin, chosen])
        defer { fixture.closeAll() }
        let source = try #require(fixture.manager.openViewer(for: origin)?.window)
        let blank = fixture.manager.documentless.open(relativeTo: source)
        defer { blank.close() }
        let opener = DocumentOpener(windowManager: fixture.manager, activeViewer: { blank })

        let first = opener.openViewer(for: chosen)
        let second = opener.openViewer(for: chosen)
        await first.value
        await second.value

        #expect(fixture.manager.controllers[chosen.normalizedPathKey]?.count == 1)
        #expect(source.tabGroup?.windows.count == 2)
    }
}
