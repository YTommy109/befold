import AppKit
@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation

/// 実リポジトリを開かず、温め要求だけを記録する索引。
/// unit テストの既定として使い、ウィンドウ生成でリポジトリを開く処理が走らないようにする。
final nonisolated class RecordingGitFileIndex: GitFileIndexing, @unchecked Sendable {
    private let lock = NSLock()
    private var _warmedPaths: [URL] = []
    /// 解決させたいリポジトリルート。既定の nil は「git 管理外」で、実 `git` は起こさない。
    /// 差分取得のようにルート解決が前提の経路をテストするときだけ渡す。
    private let repositoryRootOverride: URL?

    init(repositoryRoot: URL? = nil) {
        repositoryRootOverride = repositoryRoot
    }

    /// プロトコル要件はこちら(`forDirectoryAt:` は拡張の静的ディスパッチで、
    /// `any GitFileIndexing` 越しには上書きが効かない)。
    func repositoryRoot(forFileAt _: URL) -> URL? {
        repositoryRootOverride
    }

    var warmedPaths: [URL] {
        lock.lock(); defer { lock.unlock() }; return _warmedPaths
    }

    func trackedFileIndex(forFileAt _: URL) -> SuffixPathIndex? {
        nil
    }

    func warm(forFileAt url: URL) {
        lock.lock(); defer { lock.unlock() }
        _warmedPaths.append(url)
    }
}

/// 「File Not Found」の提示を実 NSAlert を出さずに記録する。
/// 何を提示したか(とくに「ブックマークから削除」を提示したか)の検証に使う。
@MainActor
final class FileNotFoundPresentationRecorder {
    private(set) var presentedURLs: [URL] = []
    /// 直近の提示で渡された「ブックマークから削除」の操作。nil ならボタンを出していない。
    private(set) var lastRemoveBookmarkAction: (() -> Void)?

    func record(url: URL, onRemoveBookmark: (() -> Void)?) {
        presentedURLs.append(url)
        lastRemoveBookmarkAction = onRemoveBookmark
    }
}

/// ViewerWindowManager を実 FS へ触れさせずに組み立てるテスト用フィクスチャ。
///
/// openViewer が生成する ViewerWindowController は既定では実 FileWatcher・実ファイル読込・
/// 実ディレクトリ列挙を踏むため、そのままでは Integration にせざるを得なかった。
/// ViewerWindowManager の makeStore シーム(TASK-116.13)へ
/// InMemoryFileReader + MockFileWatcher + 空の列挙を渡すことで、生成パイプラインごと unit 化する。
///
/// サイドバーの entries を検証するテストには使えない(列挙は常に空)。
/// 実列挙そのものが対象のテストは Integration に残すこと。
@MainActor
struct MockedViewerWindowManager {
    let storage: any KeyValueStorage
    let fileReader: InMemoryFileReader
    let sessionStore: SessionStore
    let recentDocumentsStore: RecentDocumentsStore
    let zoomStore: ZoomStore
    let windowFrame: WindowFrameStore
    let displayDefaults: SidebarDisplayDefaults
    /// 生成される全ウィンドウが共有する差分表示設定。機能ゲートに依存しないよう
    /// isAvailable を明示して、dev/stable いずれのビルドでも同じ挙動でテストする。
    let diffDisplayPreference: DiffDisplayPreference
    /// 生成される全ウィンドウが共有する差分の取得元。既定は nil(差分を取りに行かない)で、
    /// 差分に無関心なテストが実リポジトリへの差分取得を起こさないことを保証する。
    /// 差分を測るテストは init の diffReader へスタブを渡す。
    let diffLoader: GitDiffLoader
    /// 本番 UserDefaults へ書かないよう、隔離 storage で明示的に生成して注入する。
    let bookmarkStore: BookmarkStore
    /// 生成される全ウィンドウが共有する git 索引。実 `git` を起動しない記録用フェイク。
    let gitFileIndex: RecordingGitFileIndex
    let recentRepositoriesStore: RecentRepositoriesStore
    /// 存在しないファイルを開こうとしたときの提示記録(実 NSAlert は出さない)。
    let fileNotFoundPresentations: FileNotFoundPresentationRecorder
    let manager: ViewerWindowManager

    /// - Parameters:
    ///   - files: 存在するものとして扱う URL。VWM の存在ガードと、
    ///     生成される ViewerStore の読込の双方が同じ InMemoryFileReader を共有する。
    ///   - directories: 存在するディレクトリとして扱う URL(例: フォルダーオープンのフォールバック検証)。
    ///   - diffReader: 渡すと、生成される全ウィンドウが共有する GitDiffLoader をこの取得器で作る。
    ///     既定の nil はローダー自体を持たない(差分を取りに行かない)。
    /// テスト用の `ViewerStore` を作る口。init の行数を上限内に収めるため外へ出してある
    /// （`function_body_length`）。
    private static func makeStoreFactory(
        fileReader: InMemoryFileReader, lineNumbers: WindowDefault<Bool>
    ) -> () -> ViewerStore {
        {
            // 本番と同じく、束の保存値から窓ごとに出発点を作る(TASK-945.2)。
            ViewerStore(
                lineNumbers: lineNumbers.binding(),
                watcherFactory: { _, _, _, _ in MockFileWatcher() },
                fileReader: fileReader
            )
        }
    }

    init(
        files: [URL], directories: [URL] = [], prefix: String = "ViewerWindowManagerTests",
        contents: String = "graph TD;", repositoryRoot: URL? = nil,
        diffReader: (any GitDiffReading)? = nil
    ) {
        let storage = InMemoryKeyValueStorage()
        let fileReader = InMemoryFileReader(
            files: Dictionary(uniqueKeysWithValues: files.map { ($0.path, contents) }),
            directories: Set(directories.map(\.path))
        )
        self.storage = storage
        self.fileReader = fileReader
        sessionStore = SessionStore(storage: storage)
        recentDocumentsStore = RecentDocumentsStore(storage: storage, noteSystemRecent: { _ in })
        zoomStore = ZoomStore(storage: storage)
        windowFrame = WindowFrameStore(storage: storage)
        displayDefaults = SidebarDisplayDefaults(storage: storage)
        let diffDisplayPreference = DiffDisplayPreference(storage: storage)
        self.diffDisplayPreference = diffDisplayPreference
        let diffLoader = diffReader.map { GitDiffLoader(reader: $0) } ?? GitDiffLoader()
        self.diffLoader = diffLoader
        let bookmarkStore = BookmarkStore(storage: storage)
        self.bookmarkStore = bookmarkStore
        let gitFileIndex = RecordingGitFileIndex(repositoryRoot: repositoryRoot)
        self.gitFileIndex = gitFileIndex
        let recentRepositoriesStore = RecentRepositoriesStore(storage: storage)
        self.recentRepositoriesStore = recentRepositoriesStore
        let fileNotFoundPresentations = FileNotFoundPresentationRecorder()
        self.fileNotFoundPresentations = fileNotFoundPresentations
        let shared = makeViewerWindowDependencies(
            storage: storage, displayDefaults: displayDefaults,
            diffDisplayPreference: diffDisplayPreference,
            zoomStore: zoomStore, bookmarkStore: bookmarkStore
        )
        manager = ViewerWindowManager(
            sessionStore: sessionStore,
            recentDocumentsStore: recentDocumentsStore,
            shared: shared,
            diffLoader: diffLoader,
            windowFrame: windowFrame,
            fileReader: fileReader,
            presentFileNotFound: { url, onRemoveBookmark in
                fileNotFoundPresentations.record(url: url, onRemoveBookmark: onRemoveBookmark)
            },
            makeStore: Self.makeStoreFactory(fileReader: fileReader, lineNumbers: shared.lineNumberDefaults),
            makeContentView: placeholderViewerContent,
            gitFileIndex: gitFileIndex,
            recentRepositoriesStore: recentRepositoriesStore
        )
    }

    /// テスト終了時にウィンドウを閉じる。openViewer した全テストで呼ぶこと。
    func closeAll() {
        manager.allControllers.forEach { $0.close() }
    }
}

extension MockedViewerWindowManager {
    /// 窓が読み書きするものと同じ保存値。保存値は起動時に 1 回読んで覚えるので、同じ storage を
    /// 見る別インスタンスでは窓に届かない(TASK-945.2)。
    var sidebarCollapseDefaults: WindowDefault<Bool> {
        manager.shared.sidebarCollapseDefaults
    }
}
