import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 文書を持たない `ViewerWindowController`(TASK-944.1)。空タブとフォルダー窓を
/// このクラスへ寄せる前に、文書が無い状態そのものを表せることを確かめる。
@MainActor
@Suite
struct DocumentlessViewerWindowTests {
    private let file = URL(fileURLWithPath: "/tmp/documentless/a.md")

    @Test("文書無しで開いた窓は空タブの画面を出し、文書の操作を何も許さない")
    func emptyWindowHasNoDocument() {
        let fixture = ViewerWindowControllerFixture(file: file, opening: .empty(sidebarAt: nil))
        defer { fixture.close() }
        let controller = fixture.controller

        #expect(controller.fileURL == nil)
        // 一度も開いていない = 読み込みもファイル監視も始まっていない(監視は openFile が作る)。
        #expect(controller.store.currentURL == nil)
        #expect(controller.store.fileWatcher == nil)
        #expect(controller.presentationIntent.target == .empty)
        #expect(controller.capabilities == .none)
        #expect(controller.window.flatMap(ViewerTabGrouping.viewerPath(of:)) == nil)
    }

    @Test("起点の無い文書無しの窓は、ホームを起点にサイドバーを持つ")
    func emptyWindowWithoutSourceStartsAtHome() {
        let fixture = ViewerWindowControllerFixture(file: file, opening: .empty(sidebarAt: nil))
        defer { fixture.close() }

        // テスト用の依存(`makeViewerWindowDependencies`)はホームに一時ディレクトリを渡す。
        let home = FileManager.default.temporaryDirectory
        #expect(fixture.controller.fileListModel.currentDirectory.normalizedPathKey == home.normalizedPathKey)
    }

    @Test("フォルダーを渡して開いた窓は、そのフォルダーの一覧を出す")
    func folderWindowPresentsListing() {
        let folder = URL(fileURLWithPath: "/tmp/documentless")
        let fixture = ViewerWindowControllerFixture(file: file, opening: .folder(folder))
        defer { fixture.close() }

        #expect(fixture.controller.fileURL == nil)
        #expect(fixture.controller.presentationIntent.target == .folder(folder))
        #expect(fixture.controller.capabilities == .none)
        #expect(fixture.controller.fileListModel.currentDirectory.normalizedPathKey == folder.normalizedPathKey)
        // タイトルとプロキシアイコンも一覧を出しているフォルダーを指す(生成時は意図の変化が起きない)。
        #expect(fixture.controller.window?.title == folder.lastPathComponent)
        #expect(fixture.controller.window?.representedURL == folder)
    }

    @Test("文書無しの窓でファイルを選ぶと、同じ窓で文書が開く")
    func switchingFileOpensDocumentInPlace() {
        let fixture = ViewerWindowControllerFixture(file: file, opening: .empty(sidebarAt: nil))
        defer { fixture.close() }
        let controller = fixture.controller

        controller.switchFile(to: file)

        #expect(controller.fileURL?.normalizedPathKey == file.normalizedPathKey)
        #expect(controller.presentationIntent.target == .file)
        #expect(controller.window.flatMap(ViewerTabGrouping.viewerPath(of:)) == file.normalizedPathKey)
    }
}

/// 本文の意図の戻り先(TASK-944.1)。一覧を出していたフォルダーが消えたとき、
/// 文書の無い窓が `.file`(存在しない文書)を指さないこと。
@MainActor
@Suite
struct PresentationIntentRestingTargetTests {
    @Test("文書の無い窓は、フォルダーが消えると空タブの画面へ戻る")
    func documentlessFallsBackToEmpty() throws {
        let folder = try makeTemporaryDirectory()
        let intent = PresentationIntent(.empty) { false }
        intent.present(.folder(folder))
        try FileManager.default.removeItem(at: folder)

        intent.presentFileIfFolderVanished()

        #expect(intent.target == .empty)
    }

    @Test("文書を持つ窓は、フォルダーが消えると文書へ戻る")
    func documentWindowFallsBackToFile() throws {
        let folder = try makeTemporaryDirectory()
        let intent = PresentationIntent(.empty) { true }
        intent.present(.folder(folder))
        try FileManager.default.removeItem(at: folder)

        intent.presentFileIfFolderVanished()

        #expect(intent.target == .file)
    }

    @Test("文書無しの窓で、キー復帰時にフォルダーが消えていれば空タブの画面へ戻る")
    func documentlessWindowFallsBackToEmptyOnBecomingKey() throws {
        let folder = try makeTemporaryDirectory()
        let fixture = ViewerWindowControllerFixture(
            file: URL(fileURLWithPath: "/tmp/documentless/a.md"), opening: .folder(folder)
        )
        defer { fixture.close() }
        try FileManager.default.removeItem(at: folder)

        fixture.controller.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))

        #expect(fixture.controller.presentationIntent.target == .empty)
    }

    @Test("文書を渡して開いた窓は、キー復帰時にフォルダーが消えていれば文書へ戻る")
    func documentWindowFallsBackToFileOnBecomingKey() throws {
        let folder = try makeTemporaryDirectory()
        let fixture = ViewerWindowControllerFixture(file: URL(fileURLWithPath: "/tmp/documentless/a.md"))
        defer { fixture.close() }
        fixture.controller.presentationIntent.present(.folder(folder))
        try FileManager.default.removeItem(at: folder)

        fixture.controller.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))

        #expect(fixture.controller.presentationIntent.target == .file)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// 文書無しの窓に文書が入ったら、文書の台帳とセッションに載る(TASK-944.1)。
@MainActor
@Suite
struct DocumentlessWindowRegistrationTests {
    @Test("文書無しの窓で文書を開くと、台帳に登録されセッションに開いた記録が残る")
    func openingDocumentRegistersWindow() {
        let file = URL(fileURLWithPath: "/tmp/documentless-registration/a.md")
        let mocked = MockedViewerWindowManager(files: [file])
        defer { mocked.closeAll() }
        let fixture = ViewerWindowControllerFixture(file: file, opening: .empty(sidebarAt: nil))
        defer { fixture.close() }
        fixture.controller.delegate = mocked.manager.sessionSync

        fixture.controller.switchFile(to: file)

        #expect(mocked.manager.controllers[file.normalizedPathKey]?.contains { $0 === fixture.controller } == true)
        #expect(mocked.sessionStore.savedURLs().map(\.normalizedPathKey) == [file.normalizedPathKey])
    }

    @Test("文書を開かないまま閉じた窓は、台帳にもセッションにも残らない")
    func closingDocumentlessWindowLeavesNoRecord() {
        let mocked = MockedViewerWindowManager(files: [])
        defer { mocked.closeAll() }
        let fixture = ViewerWindowControllerFixture(
            file: URL(fileURLWithPath: "/tmp/documentless-registration/a.md"), opening: .empty(sidebarAt: nil)
        )
        defer { fixture.close() }
        fixture.controller.delegate = mocked.manager.sessionSync

        mocked.manager.sessionSync.viewerWindowDidBecomeKey(fixture.controller)
        mocked.manager.sessionSync.viewerWindowWillClose(fixture.controller)

        #expect(mocked.manager.controllers.isEmpty)
        #expect(mocked.sessionStore.savedURLs().isEmpty)
    }
}
