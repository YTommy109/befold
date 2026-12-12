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
    let defaults: UserDefaults
    let zoomStore: ZoomStore
    let bookmarkStore: BookmarkStore
    let controller: ViewerWindowController

    init(
        file: URL,
        // 窓が最初に出すもの。nil なら `file` を文書として開く。文書の無い窓のテストは
        // `.empty` / `.folder` を渡す(`file` はストアの読める範囲にだけ入る)。
        opening: ViewerWindowOpening? = nil,
        extraFiles: [URL] = [],
        contents: String = "graph TD;",
        realFileSystem: Bool = false,
        prefix: String = "ViewerWindowControllerFixture",
        defaults: UserDefaults? = nil,
        zoomStore: ZoomStore? = nil,
        bookmarkStore: BookmarkStore? = nil,
        displayDefaults: SidebarDisplayDefaults? = nil,
        diffDisplayPreference: DiffDisplayPreference? = nil,
        diffLoader: GitDiffLoader? = nil,
        initialFrameDescriptor: String? = nil,
        initialSortOrder: befold.SortOrder? = nil,
        initialListing: SidebarListingSeed? = nil,
        showLineNumbersOverride: Bool? = nil,
        displayModeOverride: ViewerDisplayMode? = nil,
        gitStatusStore: GitStatusStore = GitStatusStore(),
        gitFileIndex: any GitFileIndexing = DisabledGitFileIndex(),
        sidebarGit: (any SidebarGitReading)? = nil,
        documentRenderer: (any DocumentRendering)? = nil,
        openFileElsewhere: @escaping (URL, OpenDisposition, NewTabPlacement, NSWindow?) -> Void = { _, _, _, _ in },
        externalOpener: @escaping (URL) -> Void = { _ in }
    ) {
        let defaults = defaults ?? makeIsolatedDefaults(prefix: prefix)
        let zoomStore = zoomStore ?? ZoomStore(defaults: defaults)
        let bookmarkStore = bookmarkStore ?? BookmarkStore(defaults: defaults)
        self.defaults = defaults
        self.zoomStore = zoomStore
        self.bookmarkStore = bookmarkStore

        let store = realFileSystem
            ? nil
            : Self.makeInMemoryStore(
                files: [file] + extraFiles, contents: contents, defaults: defaults
            )

        controller = ViewerWindowController(
            opening: opening ?? .document(file),
            defaults: defaults,
            shared: makeViewerWindowDependencies(
                defaults: defaults, displayDefaults: displayDefaults,
                diffDisplayPreference: diffDisplayPreference,
                zoomStore: zoomStore, bookmarkStore: bookmarkStore
            ),
            diffLoader: diffLoader,
            gitFileIndex: gitFileIndex,
            gitStatusStore: gitStatusStore,
            sidebarGit: sidebarGit,
            initialFrameDescriptor: initialFrameDescriptor,
            initialSortOrder: initialSortOrder,
            inheriting: SidebarInheritance.Seed(
                listing: initialListing, expansion: [:], sidebarCollapsed: nil, replacement: nil
            ),
            showLineNumbersOverride: showLineNumbersOverride,
            cliOverrides: CLIDisplayOverrides(mode: displayModeOverride),
            store: store,
            makeContentView: placeholderViewerContent,
            documentRenderer: documentRenderer,
            openFileElsewhere: openFileElsewhere,
            externalOpener: externalOpener
        )
    }

    /// 実 FS を踏まないテスト用の ViewerStore。realFileSystem: true のときは
    /// 既定生成（実 FileWatcher + DefaultFileReader）に任せるため作らない。
    private static func makeInMemoryStore(
        files: [URL], contents: String, defaults: UserDefaults
    ) -> ViewerStore {
        var dict: [String: String] = [:]
        for url in files {
            dict[url.path] = contents
        }
        return ViewerStore(
            watcherFactory: { _, _, _, _ in MockFileWatcher() },
            fileReader: InMemoryFileReader(files: dict),
            defaults: defaults
        )
    }

    /// controller.close() の別名。テストは defer { fixture.close() } を置く。
    func close() {
        controller.close()
    }
}
