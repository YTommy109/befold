import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import SwiftUI

/// テストで content ペイン(実 WKWebView)の代わりに使う空ビュー。
/// MockedViewerWindowManager / ViewerWindowControllerFixture の双方から使う。
@MainActor
func placeholderViewerContent() -> AnyView {
    AnyView(Color.clear)
}

/// ViewerWindowController を実 WKWebView 無しで組み立てるテスト用フィクスチャ。
/// 既定は InMemoryFileReader + MockFileWatcher(実 FS を踏まない)。
/// 実 FS の列挙・rename を検証する Integration は realFileSystem: true を渡す
/// (その場合 store は既定生成 = 実 FileWatcher + DefaultFileReader)。
@MainActor
struct ViewerWindowControllerFixture {
    let storage: any KeyValueStorage
    let zoomStore: ZoomStore
    let bookmarkStore: BookmarkStore
    let controller: ViewerWindowController
    /// 監視(モック)が受け取ったリネームの通知先。`simulateRename(to:)` が呼ぶ。
    private let onRenameBox = LockedBox<(@MainActor @Sendable (URL) -> Void)?>(nil)

    init(
        file: URL,
        // 窓が最初に出すもの。nil なら `file` を文書として開く。文書の無い窓のテストは
        // `.empty` / `.folder` を渡す(`file` はストアの読める範囲にだけ入る)。
        opening: ViewerWindowOpening? = nil,
        extraFiles: [URL] = [],
        contents: String = "graph TD;",
        realFileSystem: Bool = false,
        prefix: String = "ViewerWindowControllerFixture",
        storage: (any KeyValueStorage)? = nil,
        zoomStore: ZoomStore? = nil,
        bookmarkStore: BookmarkStore? = nil,
        displayDefaults: SidebarDisplayDefaults? = nil,
        diffDisplayPreference: DiffDisplayPreference? = nil,
        diffLoader: GitDiffLoader? = nil,
        initialFrameDescriptor: String? = nil,
        initialListing: SidebarListingSeed? = nil,
        cliOverrides: CLIDisplayOverrides = .none,
        gitStatusStore: GitStatusStore = GitStatusStore(),
        gitFileIndex: any GitFileIndexing = DisabledGitFileIndex(),
        sidebarGit: (any SidebarGitReading)? = nil,
        documentRenderer: (any DocumentRendering)? = nil,
        mainMenu: @escaping () -> NSMenu? = { nil },
        openFileElsewhere: @escaping (URL, OpenDisposition, NewTabPlacement, NSWindow?) -> Void = { _, _, _, _ in },
        externalOpener: @escaping (URL) -> Void = { _ in }
    ) {
        let storage = storage ?? InMemoryKeyValueStorage()
        let zoomStore = zoomStore ?? ZoomStore(storage: storage)
        let bookmarkStore = bookmarkStore ?? BookmarkStore(storage: storage)
        self.storage = storage
        self.zoomStore = zoomStore
        self.bookmarkStore = bookmarkStore

        let source = realFileSystem
            ? nil
            : Self.makeInMemorySource(files: [file] + extraFiles, contents: contents, onRenameBox: onRenameBox)

        controller = ViewerWindowController(
            opening: opening ?? .document(file),
            shared: makeViewerWindowDependencies(
                storage: storage, displayDefaults: displayDefaults,
                diffDisplayPreference: diffDisplayPreference,
                zoomStore: zoomStore, bookmarkStore: bookmarkStore, mainMenu: mainMenu
            ),
            diffLoader: diffLoader,
            gitFileIndex: gitFileIndex,
            gitStatusStore: gitStatusStore,
            sidebarGit: sidebarGit,
            initialFrameDescriptor: initialFrameDescriptor,
            inheriting: SidebarInheritance.Seed(
                listing: initialListing, expansion: [:], sidebarCollapsed: nil
            ),
            cliOverrides: cliOverrides,
            source: source,
            makeContentView: placeholderViewerContent,
            documentRenderer: documentRenderer,
            openFileElsewhere: openFileElsewhere,
            externalOpener: externalOpener
        )
    }

    /// 実 FS を踏まないテスト用の DocumentSource。realFileSystem: true のときは
    /// 既定生成（実 FileWatcher + DefaultFileReader）に任せるため作らない。
    private static func makeInMemorySource(
        files: [URL], contents: String,
        onRenameBox: LockedBox<(@MainActor @Sendable (URL) -> Void)?>
    ) -> DocumentSource {
        var dict: [String: String] = [:]
        for url in files {
            dict[url.path] = contents
        }
        return DocumentSource(
            watcherFactory: { _, _, _, onRename in
                onRenameBox.set(onRename)
                return MockFileWatcher()
            },
            fileReader: InMemoryFileReader(files: dict)
        )
    }

    /// 監視がファイルのリネーム・移動を検知した形を起こす。本番と同じく store が要求中の URL を
    /// 新しいパスへ変えてから窓の `handleRename` へ届く(窓の `handleRename` を直に呼ぶと、
    /// store の URL が古いまま残り、本番では起きない状態になる)。
    func simulateRename(to newURL: URL) {
        onRenameBox.get()?(newURL)
    }

    /// controller.close() の別名。テストは defer { fixture.close() } を置く。
    func close() {
        controller.close()
    }
}
