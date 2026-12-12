import AppKit
import BefoldKit
import BefoldRenderKit
import SwiftUI

/// 1 ファイルに対応する 1 ウィンドウを管理する NSWindowController。
/// SwiftUI の ViewerContentView を NSHostingView 経由で表示する。
///
/// この型自身が持つのは**依存の保持と生成手順**だけで、実際の仕事は責務ごとの拡張と
/// 協働オブジェクトへ分かれている。どこに何があるかは次のとおり。
///
/// | 置き場所 | 責務 |
/// |---|---|
/// | `ViewerWindowAssembler` | ウィンドウ生成時の組み立てと配線(分割ビュー・サイドバー・WebView コマンド・購読) |
/// | `+FileNavigation` | 提示対象の移動(ファイル切替・リネーム追随・フォルダー移動・履歴) |
/// | `ViewerDocumentPresenter` | 文書の状態の遷移(表示モード・倍率・スクロール位置)と提示開始の 3 契機 |
/// | `+Capabilities` | 提示状態からの能力導出(ADR 0002 段 2) |
/// | `ViewerDiffPresenter` | git 差分の非同期取得・世代管理・レイアウト設定 |
/// | `+MenuActions` | メニュー/ツールバー由来の @objc アクションの受け口(有効判定の対応表は `ViewerMenuValidator`) |
/// | `+References` | 本文中のリンク・パス参照を開く(右クリックメニューは `ReferenceMenuPresenter`) |
/// | `+SidebarHost` / `+Renderer` / `+WindowDelegate` | 各プロトコル準拠(外から来る契機の受け口) |
/// | `ViewerWindowChrome` | NSWindow そのものの生成・外観・フレーム決定(窓を 1 枚しか知らない) |
final class ViewerWindowController: NSWindowController {
    /// 表示状態(ファイル種別・ソース表示可否・行番号表示)。ViewerToolbarHost 経由でツールバーにも公開する。
    let store: ViewerStore
    /// ファイル毎の永続表示状態(倍率)。全ウィンドウ共有。
    let zoomStore: ZoomStore
    /// git 差分の取得・世代管理・レイアウト設定。差分に関する状態はすべて向こう側に置く。
    /// 生成は init 1 箇所きり(host に self を要るため lazy)。
    lazy var diffPresenter = ViewerDiffPresenter(
        loader: diffLoader, gitFileIndex: gitFileIndex, store: store,
        displayPreference: diffDisplayPreference,
        currentURL: { [weak self] in self?.fileURL },
        capabilities: { [weak self] in self?.capabilities ?? .none }
    )
    /// 差分のレイアウト設定。全ウィンドウ共有(差分を出すかどうかは store の表示モードが持つ)。
    /// 判断は diffPresenter が持ち、ここは生成時の受け渡しと共有インスタンスの照合のために保つ。
    let diffDisplayPreference: DiffDisplayPreference
    /// 差分の取得元。全ウィンドウで 1 個を共有する(生成元は ViewerWindowManager 一箇所)。
    /// 機能が無効なビルドでは nil で、差分取得を一切行わない。
    let diffLoader: GitDiffLoader?

    /// 差分表示モードかどうか。実体は diffPresenter(ここは外向きの入口)。
    var isDiffShown: Bool {
        diffPresenter.isDiffShown
    }

    /// 差分レイアウトが左右分割か(ViewerToolbarHost の要求)。
    var isDiffLayoutSideBySide: Bool {
        diffPresenter.isLayoutSideBySide
    }

    /// 表示中ファイルの差分を取り直す。契機は表示モード遷移と提示開始(どちらも `ViewerDocumentPresenter`
    /// へ注入するクロージャ。提示開始は TASK-942)、git 状態の反映(`+SidebarHost` の `gitContextDidChange`)。
    /// どれもここを通す(`diffPresenter.refresh()` を直接呼ぶと、TASK-330 の
    /// 「バッジと差分の更新契機を 1 つにする」をこの doc から追う人が生きた契機を見落とす)。
    func refreshDiff() {
        diffPresenter.refresh()
    }

    /// 直近の取り直しの反映タスク。完了を待てる観測点はここだけ(TASK-437)。
    var diffRefreshTask: Task<Void, Never>? {
        diffPresenter.refreshTask
    }

    /// 検索の 3 トグル。使うのは分割ビューの組み立て(`ViewerWindowAssembler`)だけ。
    let findOptionsPreference: FindOptionsPreference
    /// 見出しジャンプの設定。窓の生成時に読んだ出発点と、変更の書き戻し口。
    let headingJump: HeadingJumpLevelBinding
    /// コードフォント設定。使うのは分割ビューの組み立てと、設定変更時の再注入(`+SidebarHost`)。
    let codeFontPreference: CodeFontPreference
    /// CSV/TSV の数値表示設定。ViewerWindowManager と同じ 1 個を受け取る。
    let csvNumberFormatPreference: CsvNumberFormatPreference
    /// ブックマークの永続化。使うのはブックマークのトグルと状態参照(`+MenuActions`)だけ。
    let bookmarkStore: BookmarkStore
    /// ウィンドウ生成時のサイドバー初期開閉状態。解決(記憶の引き継ぎ・CLI からの強制表示など)は
    /// ViewerWindowManager.openViewer が行い、ここでは結果を受け取って渡すだけにする。
    let initialSidebarCollapsed: Bool
    /// この窓の種別(TASK-593.2)。**生成時に決まり、以後変わらない**——`let` にしてあるのが
    /// その担保で、ツールバーの有無・タブ合流・サイドバーの可否をあとから覆せる経路を作らない。
    let kind: ViewerWindowKind
    /// 別のタブ/ウィンドウでファイルを開く処理。タブ結合の基準にするため自分のウィンドウも渡し、
    /// タブの置き場所(`NewTabPlacement`)は開いた元が必ず指定する。本番では ViewerWindowManager 経由で注入する。
    let openFileElsewhere: (URL, OpenDisposition, NewTabPlacement, NSWindow?) -> Void
    /// この窓の文書から最後に派生したタブ(TASK-611)。次の派生タブをこの直後へ入れてクリック順に並べる。
    weak var lastSpawnedTab: NSWindow?
    /// 外部 URL(http/https)をブラウザで開く処理。本番では NSWorkspace 経由。
    /// テストが実ブラウザを起動せずに済むよう注入可能にしている。
    /// 渡す先は referenceMenu と referenceActions.openExternal の 2 箇所だけ。
    /// 後者は `+References` にあるため file-private では届かず internal にしている
    /// (外から直接呼ぶためのものではない)。
    let externalOpener: (URL) -> Void
    /// 生成した SplitViewController への型消去参照。contentViewController が保持するため weak。
    /// 代入は組み立て時(`ViewerWindowAssembler`)、参照は CLI の `--sidebar`/`--no-sidebar` 適用(`+FileNavigation`)。
    weak var sidebarCollapsible: (any SidebarCollapsible)?
    /// 二本指スワイプによるファイル履歴ナビゲーション検知。
    /// 開始は `ViewerWindowAssembler`、停止は `+WindowDelegate` の windowWillClose。
    var swipeMonitor: SwipeHistoryMonitor!
    /// スライド窓の前後移動キー。**通常のビューア窓では nil**(TASK-593.3)。
    /// 取り付けは `ViewerWindowAssembler.wireEventMonitors(for:on:)`、停止は windowWillClose。
    var slideKeyMonitor: SlideKeyMonitor?
    /// ツールバー。**スライド窓では nil**(TASK-593.2)で、Optional が「持たない窓がある」ことの担保。
    private(set) var toolbarController: ViewerToolbarController?
    /// この窓の描画面の束(proxy と adapter)。面が増えても窓が持つのはこれ 1 本のまま
    /// (TASK-564.6)。テスト(@testable)が差し込めるよう private にしない。
    private(set) var surfaces: DocumentSurfaces
    /// WebView 操作系メニューアクション(ズーム・印刷・検索・スクロール位置保存)の実処理。
    /// 生成は init 1 箇所きり。使うのは `+MenuActions` / `ViewerDocumentPresenter` /
    /// `+FileNavigation` / `+SidebarHost`。
    private(set) var documentCommands: DocumentCommandController!
    /// 表示モード・倍率・スクロール位置の遷移(ADR 0002 段 1)。提示状態の判断はすべて向こう側。
    /// documentCommands の生成後にしか作れないため lazy(参照はどれも init の後段以降)。
    lazy var documentPresenter = ViewerDocumentPresenter(
        store: store, zoomStore: zoomStore, documentCommands: documentCommands,
        currentDocument: currentDocument,
        canSelect: { [weak self] mode in self?.canSelect(mode) ?? false },
        refreshToolbar: { [weak self] in self?.refreshUIState() },
        refreshDiff: { [weak self] in self?.refreshDiff() },
        refreshGitStatuses: { [weak self] in self?.sidebar.refreshGitStatuses(policy: .always) }
    )

    // MARK: - 提示状態の遷移(実体は documentPresenter。ここは外から呼ばれる入口)

    /// 表示モードを変える唯一の入口(⌘1〜⌘3・⌘U・ツールバーも最終的にここを通る)。
    func setDisplayMode(_ newValue: ViewerDisplayMode) {
        documentPresenter.setDisplayMode(newValue)
    }

    /// 差分の有無を保ったまま表示の側を選ぶ(ViewerToolbarHost の要求。メニュー ⌘1 / ⌘2 も通る)。
    func selectSide(toSource: Bool) {
        documentPresenter.selectSide(toSource: toSource)
    }

    /// 差分の比較基準(SidebarNavigatorHost / FileListViewDelegate の要求)。実体は store、書き込み口は presenter。
    var comparisonTarget: GitComparisonTarget {
        store.comparisonTarget
    }

    /// 永続化を伴わない表示モードの反映(復元・リネーム追随)。
    func applyDisplayMode(_ newValue: ViewerDisplayMode) {
        documentPresenter.applyDisplayMode(newValue)
    }

    /// CLI の `--source` / `--preview` / `--diff` / `--compare` の適用。
    func applyCLIDisplay(_ overrides: CLIDisplayOverrides) {
        documentPresenter.applyCLIDisplay(overrides)
    }

    /// 提示開始(保存値の読み込みと差分の取得開始)。保存値を読んでよい 3 契機のうちの 2 つ(オープン・切替)から呼ぶ。
    func beginPresentingDocument(at url: URL) {
        documentPresenter.beginPresentingDocument(at: url)
    }

    /// 書き換え前の save-before-mutate。
    func saveScrollPositionBeforeTransition() {
        documentPresenter.saveScrollPositionBeforeTransition()
    }

    /// 退場側の保存完了をライブな復元値へ追いつかせる。
    func applySavedScrollPositionToLiveValue(_ position: Double, for url: URL, mode: ViewerBridge.ViewMode) {
        documentPresenter.applySavedScrollPositionToLiveValue(position, for: url, mode: mode)
    }

    /// 表示モードの唯一の真実の源は store。二重保持を避けるため委譲する。
    var displayMode: ViewerDisplayMode {
        store.displayMode
    }

    /// セグメント・メニューのチェックが指し示すモード(詳細は ViewerStore を参照)。
    var effectiveDisplayMode: ViewerDisplayMode {
        store.effectiveDisplayMode
    }

    var isSourceMode: Bool {
        store.isSourceMode
    }

    /// 提示中の文書 URL への共有参照。窓の子(`ViewerDocumentPresenter` /
    /// `DocumentCommandController`)へ同じ 1 個を渡し、旧 URL の捕捉を構造で防ぐ。
    let currentDocument: CurrentDocumentRef
    /// 現在表示中ファイルの URL(保持先は store.currentURL)。文書を持たずに開いた窓では最初の切替まで nil。
    var fileURL: URL? {
        currentDocument.url
    }

    /// 本文に何を出すか(ADR 0013)。書くのは利用者の操作を受けた入口だけで、
    /// サイドバー(`sidebar`)へは渡さない。
    let presentationIntent: PresentationIntent
    /// サイドバー(一覧・選択同期・フォルダ移動)と戻る/進む履歴を担うナビゲータ。
    let sidebar: SidebarNavigator
    /// サイドバーのファイル一覧と選択状態。リネームやキーウィンドウ化に合わせて更新する。
    var fileListModel: FileListModel {
        sidebar.fileListModel
    }

    /// このウィンドウの戻る/進む履歴(読み取り専用)。ツールバーとメニュー判定は
    /// 写しではなくこれを直接読む(TASK-458)。
    var navigationHistory: NavigationHistory {
        sidebar.navigationHistory
    }

    /// ウィンドウイベントの通知先。ViewerWindowManager が実装する。
    weak var delegate: ViewerWindowControllerDelegate?

    /// このウィンドウが属する git リポジトリ(worktree の場合はそのルート)。
    /// 非 git ファイルの場合は nil。ViewerWindowManager.openViewer が解決結果を設定する。
    var repositoryRoot: URL?

    /// git 追跡ファイルの索引。本番では ViewerWindowManager が持つ単一インスタンスが
    /// 注入され、全ウィンドウで共有する。
    let gitFileIndex: any GitFileIndexing
    /// パス参照の解決(索引の先読み・クリック時のオープン・表示時の一括解決)を担う。
    /// fileReader は store と共有する(既存の fileExists/isExistingFile 共有と同じ理由で
    /// InMemoryFileReader 注入テストと整合させる)。
    lazy var referenceCoordinator = ReferenceResolutionCoordinator(
        baseURL: { [weak self] in self?.fileURL }, actions: referenceActions,
        fileReader: store.fileReader, gitIndex: gitFileIndex
    )
    /// 参照の右クリックメニュー(項目定義・表示・実行)。`@objc` アクションを含めて向こう側に閉じる。
    lazy var referenceMenu = ReferenceMenuPresenter(
        relativePathForCopy: { [weak self] url in self?.fileListModel.relativePathForCopy(url) },
        openReference: { [weak self] url, disposition in self?.openReference(url, disposition: disposition) },
        externalOpener: externalOpener
    )

    // MARK: - Initialization

    /// 生成手順は 3 段に分かれる。**この並びには順序制約があり、各段の間に
    /// 「なぜその順でなければならないか」をコメントで残してある。** 工程の中身は
    /// `ViewerWindowAssembler.swift` へ移してあるが、順序はここでしか読めない。
    ///
    /// 1. `super.init` 前 — 保存プロパティの確定とウィンドウ・サイドバーの生成
    /// 2. `super.init` 直後 — self を要る協働オブジェクトの生成とコンテンツの取り付け
    /// 3. 最後 — 購読の配線と提示開始
    ///
    /// - Parameter shared: 窓の生成経路を素通しする共有物の束(表示設定・ストア)。本番では
    ///   `ViewerWindowManager` が持つものをそのまま受け取る。個々のフィールドの意味と、
    ///   束に入れていないものの理由は `ViewerWindowDependencies` の doc を参照。
    /// - Parameter gitFileIndex: git 追跡ファイルの索引。本番では ViewerWindowManager が持つ
    ///   単一インスタンスを必ず渡し、同じリポジトリを開く複数ウィンドウで照合索引と
    ///   index の列挙を共有する。デフォルトは何も読まない(リポジトリを開かない)索引であり、
    ///   パス解決に無関心なテストが省略できるようにするためのもの。実インスタンスを
    ///   デフォルトにすると、注入を書き忘れたときに共有されない別個体が静かに生まれ、
    ///   ウィンドウごとに index の列挙を重複実行してしまう。
    /// - Parameter gitStatusStore: サイドバーの git 状態バッジの取得元。本番では AppDelegate が
    ///   生成した単一インスタンスを渡す。デフォルトはルート解決が常に nil を返す無効化状態で、
    ///   注入を省略したテストが実リポジトリを開かないことを保証する。
    /// - Parameter sidebarGit: テスト専用シーム。サイドバーの git 読み取り(基準ディレクトリ解決・
    ///   git 状態)を差し替える。既定の nil は `gitFileIndex` と `gitStatusStore` から作る本番経路。
    ///   解決を async の境界で足止めしたいテストが使う(同期の索引を塞ぐと、待ちに壁時計の
    ///   上限が要り、その上限が MainActor の混雑を測ってしまう / TASK-665)。
    /// - Parameter store: 同上。表示状態に無関心なテストが省略できるようにする。
    /// - Parameter makeContentView: テスト専用シーム。コンテンツペイン(ViewerContentView / 実 WKWebView)を
    ///   差し替える。既定の nil は本番経路(実 WKWebView を生成する)。サイドバー(FileListView)と
    ///   分割ビュー配線は差し替え対象外。
    /// - Parameter documentRenderer: テスト専用シーム。文書への操作(ズーム・検索・印刷・
    ///   スクロール位置の問い合わせ)の実行先を差し替える。既定の nil は本番経路
    ///   (WKWebView を駆動する WebViewDocumentRenderer)。位置の問い合わせは JS の
    ///   ラウンドトリップを挟むため、完了タイミングを制御したいテストがここを使う。
    /// - Parameter openFileElsewhere: 同上。別タブ/別ウィンドウでのオープン先。デフォルトは AppDelegate 経由。
    /// - Parameter externalOpener: 同上。外部 URL(http/https)を開く処理。デフォルトは NSWorkspace 経由。
    /// 共有物を受け取る引数に既定値を付けない理由と、既定値を残してある引数の区別は
    /// `ViewerWindowManager.init` の doc コメントを参照(同じ規則が両方に掛かる)。
    /// この型では `gitStatusStore` の既定値だけが例外で、それは共有インスタンスの
    /// 受け渡しではなく「git 状態を持たない縮退状態」を表す(`gitFileIndex` の既定が
    /// `DisabledGitFileIndex` なのと同じ)。
    init(
        opening: ViewerWindowOpening, defaults: UserDefaults = .standard,
        shared: ViewerWindowDependencies,
        diffLoader: GitDiffLoader? = nil,
        gitFileIndex: any GitFileIndexing = DisabledGitFileIndex(),
        gitStatusStore: GitStatusStore = GitStatusStore(),
        sidebarGit: (any SidebarGitReading)? = nil,
        initialSidebarCollapsed: Bool = true,
        kind: ViewerWindowKind = .viewer,
        initialFrameDescriptor: String? = nil,
        // CLI の `--sort` による初期並び順の指定。nil なら保存された既定値から始める。
        initialSortOrder: SortOrder? = nil,
        // CLI の `--hidden-files`/`--no-hidden-files` による初期値の指定。
        // nil なら保存された既定値から始める。この起動限りの上書きで既定値は書き換えない。
        initialShowHiddenFiles: Bool? = nil,
        // 起点となった窓から引き継ぐ一覧・展開・位置(TASK-532 / TASK-914)。一覧を引き継げるかの
        // 判定は SidebarListingSeed.canApply(to:) が持つ。既定は空から始める。
        inheriting seed: SidebarInheritance.Seed = .none,
        showLineNumbersOverride: Bool? = nil,
        cliOverrides: CLIDisplayOverrides = .none,
        store: ViewerStore? = nil,
        makeContentView: (() -> AnyView)? = nil,
        documentRenderer: (any DocumentRendering)? = nil,
        openFileElsewhere: @escaping (URL, OpenDisposition, NewTabPlacement, NSWindow?) -> Void = {
            AppDelegate.shared?.openViewer(for: $0, disposition: $1, placement: $2, relativeTo: $3)
        },
        externalOpener: @escaping (URL) -> Void = { url in NSWorkspace.shared.open(url) }
    ) {
        zoomStore = shared.zoomStore
        diffDisplayPreference = shared.diffDisplayPreference
        self.diffLoader = diffLoader
        findOptionsPreference = shared.findOptionsPreference
        // 保存値を読むのは窓の生成時のこの 1 回だけ。以後は記録口しか触らない。
        headingJump = shared.headingJumpLevelDefaults.binding
        codeFontPreference = shared.codeFontPreference
        csvNumberFormatPreference = shared.csvNumberFormatPreference
        bookmarkStore = shared.bookmarkStore
        self.gitFileIndex = gitFileIndex
        self.initialSidebarCollapsed = initialSidebarCollapsed
        self.kind = kind
        self.openFileElsewhere = openFileElsewhere
        self.externalOpener = externalOpener
        // 後段の makeWebViewCommands と makeSplitViewController が両方これを読む。
        surfaces = DocumentSurfaces(webRenderer: documentRenderer, findOptions: shared.findOptionsPreference)
        let store = store ?? ViewerStore(defaults: defaults)
        // store が呼び出し元から明示注入された場合でも上書きが反映されるよう、
        // store の生成元にかかわらずここで一律に適用する(sourceModeOverride と同じ方針)。
        if let showLineNumbersOverride { store.lineNumbersSetting.applyOverride(showLineNumbersOverride) }
        // 空タブで変えた比較基準は、最初の git 状態と差分の取得より前、CLI の上書きより前に当てる。
        if let target = seed.replacement?.comparisonTarget { store.comparisonTarget = target }
        self.store = store
        currentDocument = CurrentDocumentRef(store: store, initialURL: opening.documentURL)
        presentationIntent = PresentationIntent(opening.initialTarget, hasDocument: currentDocument.hasDocument)
        let git = sidebarGit ?? SidebarGitReader(fileIndex: gitFileIndex, statusStore: gitStatusStore)
        sidebar = ViewerWindowAssembler.makeSidebarNavigator(
            opening: opening, position: seed.replacement?.position, shared: shared, git: git,
            overrides: SidebarDisplayOverrides(sortOrder: initialSortOrder, showHiddenFiles: initialShowHiddenFiles)
        )
        let window = ViewerWindowChrome.makeWindow(opening: opening, kind: kind)

        super.init(window: window)

        // ここから先は self を使う。toolbarController は self(ViewerToolbarHost)を要るため
        // super.init より前には作れない。
        toolbarController = ViewerWindowAssembler.makeToolbarController(for: self, on: window)
        documentCommands = ViewerWindowAssembler.makeWebViewCommands(for: self)
        // contentViewController の設定でウィンドウがビューのフィッティングサイズに
        // リサイズされるため、フレームの確定はその後に行う。
        window.contentViewController = ViewerWindowAssembler.makeSplitViewController(
            for: self, sidebarState: shared.sidebarState, contentOverride: makeContentView
        )
        DocumentFileDropView.install(on: window)
        ViewerWindowChrome.applyInitialFrame(
            initialFrameDescriptor, to: window, kind: kind,
            isOccupied: ViewerWindowAssembler.isOriginOccupiedByAnotherViewer(excluding: window)
        )
        // delegate の設定はフレーム確定後にする。init 中のリサイズ
        // (contentViewController 設定によるフィッティングサイズ化など)が
        // windowDidResize 経由で保存されるのを防ぐ
        window.delegate = self
        ViewerWindowAssembler.wireEventMonitors(for: self, on: window)
        ViewerWindowAssembler.wirePresentationTargetChange(for: self)
        ViewerWindowAssembler.openInitialDocument(
            for: self, at: opening.documentURL, adopting: seed.listing, expanding: seed.expansion
        )
        guard let fileURL = opening.documentURL else { return } // 文書無しの窓は最初の切替で提示を始める
        // クリック時解決(pathResolver)の git 追跡ファイル索引を先読みしておく。
        referenceCoordinator.warm(forFileAt: fileURL)
        // 直接開いた場合も、切替(performFileSwitch)と同じく保存済みのソース表示モードを復元する。
        // CLI から --source/--preview/--diff が指定された場合はそちらを優先し、保存値は書き換えない(この起動限りの上書き)。
        // 上書きの適用は applyCLIDisplay に寄せる。既に開いているウィンドウを指定して
        // 開き直した経路(ViewerWindowManager.openViewer)と同じ降格規則を通すため。
        applyCLIDisplay(cliOverrides)
        if cliOverrides.mode == nil {
            documentPresenter.applyRestoredDisplayMode(for: fileURL)
        }
        // 提示開始(オープン)。倍率とスクロール位置の保存値を読むのはここと performFileSwitch だけ。
        // 表示モードのキーから引くため、applyDisplayMode の後に呼ぶこと。
        beginPresentingDocument(at: fileURL)
        sidebar.recordHistory()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }
}

// MARK: - ViewerToolbarHost

/// ツールバーが要る 12 個の要求は、責務ごとの拡張(`+Capabilities` / `+MenuActions` /
/// `+FileNavigation`)と、協働オブジェクトへ委譲する本体のファサード
/// (`ViewerDocumentPresenter` 宛の「提示状態の遷移」節と、`ViewerDiffPresenter` 宛の
/// `isDiffShown` / `isDiffLayoutSideBySide`)がそれぞれ満たしている。
extension ViewerWindowController: ViewerToolbarHost {}
