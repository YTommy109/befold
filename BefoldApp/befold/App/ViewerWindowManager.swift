import AppKit
import BefoldKit
import SwiftUI

/// ビューアウィンドウの生成・管理(正規化パス → コントローラ辞書)を担う。
///
/// このファイルは共有依存を受け取る composition root と、コントローラ辞書そのものの
/// 出し入れ(`register` / `detach`)だけを持つ。個々の責務は責務名を冠した extension
/// (`ViewerWindowManager+*.swift`)へ分かれている。
///
/// - `+OpenViewer`: ウィンドウを開く経路(新規生成・既存の前面化)
/// - `+SessionSync`: 開いているウィンドウの引き当て(`window(forPath:)`)
///
/// ウィンドウイベント(クローズ・rename・ファイル切替・キー化)に伴うセッション・履歴・
/// ブックマークの追随は、この型が保持する `ViewerWindowSessionSync` が持つ
/// (`ViewerWindowControllerDelegate` 準拠もそちら)。辞書の実体はここに残り、
/// 向こうは `register` / `detach` を呼ぶ。
///
/// 協力者として `GlobalDisplayBroadcaster`(全ウィンドウへの一括反映)と
/// `RecentRepositoryRecorder`(「最近使ったリポジトリ」の記録)を持ち、
/// タブグループ規則は `ViewerTabGrouping`、既存ウィンドウへの CLI オプション適用は
/// `ViewerDisplayOptionsApplier` が持つ。
///
/// extension から参照するため、stored property の多くは private ではなく internal に
/// している。いずれも「この型と その extension だけが読む」ことを前提にした実装詳細で、
/// 型の外から触ってよい API ではない。
@MainActor
final class ViewerWindowManager {
    /// 文書を持たない窓(⌘T・フォルダーの一覧)の台帳と、それを開く口。
    private(set) lazy var documentless = DocumentlessWindows(
        makeController: { [unowned self] in makeDocumentlessController(opening: $0, options: $1, inheriting: $2) },
        allControllers: { [unowned self] in allControllers }
    )

    /// 正規化パス → そのファイルを表示中のコントローラ群。
    /// 操作中(アクティブ)のウィンドウのサイドバー切替を最優先するため、同一ファイルを
    /// 複数ウィンドウで開くことを許す(1 対 1 ではない)。Finder/CLI からの再オープンは
    /// 依然として既存ウィンドウを前面化して重複を作らないが、ウィンドウ内のファイル切替では
    /// 他ウィンドウの有無に関わらず自ウィンドウを切り替える。
    private(set) var controllers: [String: [ViewerWindowController]] = [:]

    /// 開いている全コントローラ(同一ファイルの重複ウィンドウと、文書の無い窓も含む)。
    /// 全ウィンドウへの一括反映(サイドバー・ツールバー再同期など)はこれを走査する。
    var allControllers: [ViewerWindowController] {
        controllers.values.flatMap(\.self) + documentless.controllers
    }

    let sessionStore: SessionStore
    let recentDocumentsStore: RecentDocumentsStore
    /// 窓の生成経路を素通しする共有物の束(表示設定・ストア)。全ウィンドウで同じ答えに
    /// なる必要があるものをここで 1 つ持ち、openViewer が丸ごとコントローラへ渡す。
    let shared: ViewerWindowDependencies
    /// 全ウィンドウで共有する差分の取得元。ここで 1 つ持つことが、GitDiffLoader の
    /// 「同じ要求が重なったら差分取得を二重に走らせない」を窓をまたいで成立させている。
    /// 窓ごとに持つと、同じファイルを 2 窓で開いた状態の 1 回の保存で
    /// libgit2 の差分取得が窓の数だけ走る(TASK-325)。
    let diffLoader: GitDiffLoader
    /// 新しいウィンドウの出発点になる寸法。**アプリ全体で 1 個**(AppStores が唯一の
    /// インスタンスを持つ)。既定引数を置かないのは、渡し忘れがコンパイルエラーにならず
    /// 静かに別インスタンスになるため(TASK-319 と同じ理由)。
    let windowFrame: WindowFrameStore
    /// openViewer のファイル存在ガードが使う I/O 抽象。静的な DefaultFileReader を直接叩かず
    /// ここへ集約することで、テストが InMemoryFileReader を注入して存在確認をモック化できる。
    let fileReader: any FileReading
    /// 開こうとしたファイルが無かったことの通知。第 2 引数は「ブックマークから削除」を
    /// 提示するときの操作(nil なら提示しない)。既定は実アラートで、テストが実 NSAlert を
    /// 出さずに提示内容を検証するための唯一のシーム(SessionRestorer.presentFileNotFound と同じ形)。
    let presentFileNotFound: (URL, (() -> Void)?) -> Void
    /// openViewer が生成するコントローラへ渡す ViewerStore の差し替え口。nil なら
    /// ViewerWindowController が従来どおり自前で生成する(本番の既定)。
    let makeStore: (() -> ViewerStore)?
    /// openViewer が生成するコントローラへ渡すコンテンツペインの差し替え口。nil なら
    /// ViewerWindowController が従来どおり実 ViewerContentView(実 WKWebView)を生成する(本番の既定)。
    let makeContentView: (() -> AnyView)?
    /// 生成する全ウィンドウで共有する git 追跡ファイルの索引。同じリポジトリのファイルを
    /// 全ウィンドウ・Quick Open で共有する追跡ファイル索引。複数ウィンドウで開いても
    /// index の列挙は 1 回で済み、照合索引の実体も 1 つで済む(モノレポでは
    /// ウィンドウごとの複製が無視できない大きさになる)。ウィンドウが温めた同じ
    /// インスタンスを Quick Open の候補源もそのまま使う。
    let gitFileIndex: any GitFileIndexing
    /// サイドバーの git 状態バッジの取得元。全ウィンドウで 1 個を共有し、同じリポジトリを
    /// 開いた複数ウィンドウで status の取得とキャッシュをまとめる。
    /// 既定は無効化状態(常に空)で、本番のルート解決付きインスタンスは AppDelegate が差し込む。
    var gitStatusStore = GitStatusStore()
    /// アプリ全体の表示設定を全ウィンドウへ配る一括反映。共有設定の実体(preference / store)は
    /// この型が持つものをそのまま渡すため、別インスタンスが生まれる書き方ができない。
    private(set) lazy var display = GlobalDisplayBroadcaster(
        bookmarkStore: shared.bookmarkStore,
        codeFontPreference: shared.codeFontPreference,
        csvNumberFormatPreference: shared.csvNumberFormatPreference,
        controllers: { [weak self] in self?.allControllers ?? [] }
    )
    /// 「最近使ったリポジトリ」の記録役。共有索引 `gitFileIndex` をここで渡すため、
    /// 別の索引を掴んだ recorder が生まれる書き方ができない。
    let recentRepositories: RecentRepositoryRecorder

    /// 開閉に伴うセッション・履歴・ブックマークの追随。コントローラの delegate になる。
    /// マネージャが所有し、向こうは unowned でこちらを見る。
    private(set) lazy var sessionSync = ViewerWindowSessionSync(manager: self)

    /// - Parameter shared: 窓の生成経路を素通しする共有物の束(表示設定・ストア)。
    ///   本番では必ず AppStores が持つ単一のインスタンスから組むこと。束の init に既定値が
    ///   無いことが、束の中での渡し忘れも同時に塞いでいる(ViewerWindowDependencies の doc)。
    /// - Parameter makeStore: 生成するコントローラの ViewerStore を差し替える。既定の nil では
    ///   コントローラが自前で生成するため本番挙動は変わらない。テストが実 FileWatcher と
    ///   実ファイル読込を避けて生成パイプラインごと unit 化するための唯一のシーム。
    /// - Parameter makeContentView: テスト専用シーム。生成するコントローラのコンテンツペイン
    ///   (実 WKWebView)を差し替える。既定の nil は本番経路(実 WKWebView を生成する)。
    /// - Parameter gitFileIndex: 生成する全ウィンドウで共有する git 追跡ファイルの索引。
    ///   既定は実リポジトリ(libgit2)を読む実装。テストは実リポジトリを避けるため差し替えられる。
    /// アプリ全体で 1 つの共有物(`AppStores` が持つストア・表示設定)を受け取る引数には
    /// **既定値を付けない**。付けると渡し忘れがコンパイルエラーにならず、静かに別
    /// インスタンスになって「アプリ全体で 1 つ」が破れる(実例: `DiffDisplayPreference` が
    /// 窓ごとに生成され 2 窓でトグルが同期しなかった = TASK-319)。
    ///
    /// 既定値を残してある引数は、いずれも**共有インスタンスの受け渡しではなく実装の
    /// 選択**である(`fileReader` / `gitFileIndex` は本番実装 ⇄ テスト用の差し替え、
    /// `diffLoader` はこの型が唯一の持ち主で、既定値は「その 1 つを作る」意味)。
    /// この区別が守られていることは `SharedDependencyDefaultsTests` が
    /// init の宣言を読んで検証する(TASK-558)。
    init(
        sessionStore: SessionStore, recentDocumentsStore: RecentDocumentsStore,
        shared: ViewerWindowDependencies,
        diffLoader: GitDiffLoader = GitDiffLoader(),
        windowFrame: WindowFrameStore,
        fileReader: any FileReading = DefaultFileReader(),
        presentFileNotFound: @escaping (URL, (() -> Void)?) -> Void = { url, onRemoveBookmark in
            FileNotFoundUI.present(url: url, over: nil, onRemoveBookmark: onRemoveBookmark)
        },
        makeStore: (() -> ViewerStore)? = nil,
        makeContentView: (() -> AnyView)? = nil,
        gitFileIndex: any GitFileIndexing = GitCommandFileIndex(),
        recentRepositoriesStore: RecentRepositoriesStore,
        repositoryIdentityResolver: @escaping @Sendable (URL) -> RepositoryIdentity = {
            GitRepository().repositoryIdentity(forRoot: $0)
        },
        onRepositoryRecorded: @escaping (URL) -> Void = { _ in }
    ) {
        self.gitFileIndex = gitFileIndex
        self.sessionStore = sessionStore
        self.recentDocumentsStore = recentDocumentsStore
        self.shared = shared
        self.diffLoader = diffLoader
        self.windowFrame = windowFrame
        self.fileReader = fileReader
        self.presentFileNotFound = presentFileNotFound
        self.makeStore = makeStore
        self.makeContentView = makeContentView
        recentRepositories = RecentRepositoryRecorder(
            store: recentRepositoriesStore, gitFileIndex: gitFileIndex,
            resolveIdentity: repositoryIdentityResolver, onRepositoryRecorded: onRepositoryRecorded
        )
    }

    /// 開いている全ウィンドウのタブ構成を「最近使ったリポジトリ」へ記録する(アプリ終了時)。
    /// 走査対象(`allControllers`)の組み立てを呼び出し元へ漏らさないため、ここだけ委譲で残す。
    func recordAllRecentRepositoryTabGroups() {
        recentRepositories.recordAllTabGroups(of: allControllers)
    }

    /// Window メニューの一覧を各ウィンドウの選択中タブだけに揃える。
    /// 対象の組み立て(`allControllers` の走査)を呼び出し元へ漏らさないため、ここで委譲する。
    func syncWindowsMenuMembership() {
        ViewerTabGrouping.syncWindowsMenuMembership(among: allControllers.compactMap(\.window))
    }

    /// このファイルを起点なしで開いたときに前面へ出す既存の窓があるか。
    func hasReusableWindow(for url: URL) -> Bool {
        let candidates = controllers[url.normalizedPathKey] ?? []
        return ViewerWindowOpenPolicy
            .reusableController(from: candidates, disposition: .currentTab, relativeTo: nil) != nil
    }

    /// 非同期のファイル解決を待つ間に閉じられた窓を、タブの起点へ戻さないための照合。
    func containsOpenWindow(_ window: NSWindow) -> Bool {
        allControllers.contains { $0.window === window }
    }

    /// controller を key のコントローラ群へ登録する。
    /// 辞書 `controllers` の書き換えはこのファイルの register / detach だけに閉じている
    /// (`private(set)` のまま extension から直接触らせないための入口)。
    /// 文書の無い窓に文書が入ったときもここを通るので、文書の無い窓の台帳から外す(窓はどちらか
    /// 一方にだけ載る / TASK-944.2)。
    func register(_ controller: ViewerWindowController, forKey key: String) {
        documentless.remove(controller)
        controllers[key, default: []].append(controller)
    }

    /// 文書を開かないまま閉じた窓を、文書の無い窓の台帳から外す。2 つの台帳を書き換えるのは
    /// この型だけにする(窓はどちらか一方にだけ載る)。
    func forget(_ controller: ViewerWindowController) {
        documentless.remove(controller)
    }

    /// controller を key のコントローラ群から取り除き、空になったキーは辞書から消す。
    func detach(_ controller: ViewerWindowController, fromKey key: String) {
        guard var list = controllers[key] else { return }
        list.removeAll { $0 === controller }
        controllers[key] = list.isEmpty ? nil : list
    }
}
