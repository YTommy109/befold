import AppKit
import BefoldKit
import UserNotifications

/// アプリのライフサイクル(NSApplicationDelegate)と、メニュー/レスポンダチェーンから
/// 呼ばれる `@objc` アクションの受け口。
///
/// **ここは配線点であって実装置き場ではない。** 実際の仕事は責務ごとの型が持ち、
/// アクションはそこへ転送するだけにする。
///
/// - 文書を開く: `DocumentOpener`
/// - CLI 要求の受信: `AppCLIRequestReceiver` / CLI シムの設置: `CLIShimCoordinator`
/// - Quick Open: `QuickOpenCoordinator`
/// - 自動アップデート: `AppUpdaterController`
/// - 単一インスタンスのパネル: `HostedPanelPresenter`
/// - ウィンドウ生成の合成: `ViewerWindowManagerFactory`
@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) static var shared: AppDelegate?
    /// アプリ全体で共有する永続化ストアと表示設定。束ねた 1 個を各機能へ配る。
    private let stores: AppStores
    private let windowManager: ViewerWindowManager
    private let sessionRestorer: SessionRestorer
    /// 単一インスタンスのパネルウィンドウ(About・設定・Help 配下)。
    private let panels: HostedPanelPresenter
    private let documentOpener: DocumentOpener
    private let quickOpen: QuickOpenCoordinator
    /// Sparkle の updater は delegate を weak で持つため、strong に保持し続ける必要がある
    /// (`AppUpdaterController` の doc を参照)。
    private let updater = AppUpdaterController()
    /// 生成と同時に購読が始まる。保持をやめると CLI からの起動要求が届かなくなる。
    private let cliRequestReceiver: AppCLIRequestReceiver
    private let mainMenu: MainMenuCoordinator

    override init() {
        let stores = AppStores()
        let windowManager = ViewerWindowManagerFactory.make(stores: stores)
        let documentOpener = DocumentOpener(
            windowManager: windowManager,
            activeViewer: ActiveViewerProvider.fromMainWindow,
            activeBlankTab: ActiveViewerProvider.blankTabFromMainWindow
        )
        let sessionRestorer = SessionRestorer(sessionStore: stores.sessionStore, windowManager: windowManager)
        self.stores = stores
        self.windowManager = windowManager
        self.documentOpener = documentOpener
        self.sessionRestorer = sessionRestorer
        panels = HostedPanelPresenter(
            stores: stores, windowManager: windowManager,
            openHandler: { documentOpener.openViewer(for: $0) }
        )
        quickOpen = QuickOpenCoordinator(
            stores: stores,
            gitIndex: windowManager.gitFileIndex,
            activeViewer: ActiveViewerProvider.fromMainWindow,
            activeBlankTab: ActiveViewerProvider.blankTabFromMainWindow,
            openWithoutViewer: { documentOpener.openInActiveTab($0) }
        )
        // 購読はここで始める。起動処理の後段へ倒すと、起動と同時に届いた CLI 要求の
        // ACK を取りこぼして再送を待たせることになる(AppCLIRequestReceiver の doc)。
        cliRequestReceiver = AppCLIRequestReceiver(
            onOpen: { paths, options in documentOpener.openPaths(paths, options: options) },
            onBookmark: { [windowManager] urls in windowManager.display.addBookmarks(for: urls) }
        )
        mainMenu = MainMenuCoordinator(
            stores: stores,
            sessionRestorer: sessionRestorer,
            openHandler: { documentOpener.openViewer(for: $0) }
        )
        super.init()
    }

    /// `@main` の入口。本体は必ずメインスレッドで走るため、クラスと同じ
    /// `@MainActor` 隔離のままにする(`nonisolated` を付けると Swift 6.4 以降が
    /// `main() must be '@MainActor'` で弾く。初回コミットから付いていたが、
    /// `@MainActor` な `AppDelegate()` をここで呼べている時点で実態は
    /// メインアクター上であり、宣言のほうが実態に合っていなかった)。
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        AppDelegate.shared = delegate
        app.run()
    }

    // MARK: - NSApplicationDelegate

    func applicationWillFinishLaunching(_ notification: Notification) {
        _ = DocumentController()
        sessionRestorer.captureSavedState()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        stores.recentDocumentsStore.seedIfNeeded(with: NSDocumentController.shared.recentDocumentURLs)
        mainMenu.installMainMenu()
        UNUserNotificationCenter.current().delegate = self
        sessionRestorer.restoreLastSession()
        NSApp.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [windowManager] in
            ViewerTabGrouping.rescueWindowsDetachedFromSpace(
                among: windowManager.allControllers.compactMap(\.window)
            )
        }
        updater.start()
        CLIShimCoordinator.notifyIfStale()
        pruneRecentRepositories()
    }

    /// 「最近使ったリポジトリ」メニューは保存済みリストをそのまま表示するため、
    /// 存在しなくなった worktree 等の整理は起動時にここで1回だけ非同期に行う。
    /// 併せて、残ったエントリの本体ルートごとに worktree 一覧を解決してキャッシュへ載せる
    /// (メニュー表示時には git を呼ばず、このキャッシュを読むだけにするため)。
    private func pruneRecentRepositories() {
        Task { [recentRepositoriesStore = stores.recentRepositoriesStore, worktreeCatalog = stores.worktreeCatalog] in
            await recentRepositoriesStore.pruneMissingAsync()
            let mainRootPaths = Set(recentRepositoriesStore.entries().map { $0.mainRootPath ?? $0.rootPath })
            await worktreeCatalog.refresh(mainRoots: mainRootPaths.map { URL(fileURLWithPath: $0) })
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showOpenPanel()
        }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        documentOpener.openSequentially(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // 文書を開いていない窓が前面なら、アクティブの記録は直前の値のまま残す。
        if let controller = ActiveViewerProvider.fromMainWindow(), let fileURL = controller.fileURL {
            stores.sessionStore.noteActivated(fileURL, kind: controller.kind)
        }
        // 終了時は windowWillClose が発火しないことがあるため、リポジトリ単位のタブ構成も
        // セッション全体のレイアウトと同じタイミングでスナップショットしておく。
        windowManager.recordAllRecentRepositoryTabGroups()
        stores.sessionStore.saveLayout(sessionRestorer.currentSessionLayout())
        stores.sessionStore.freeze()
        return .terminateNow
    }

    // MARK: - Actions

    /// 指定 URL のファイルをビューアウィンドウで開く(`DocumentController`・
    /// `ViewerWindowController` の参照クリックからも `AppDelegate.shared` 経由で呼ばれる)。
    func openViewer(for url: URL) {
        documentOpener.openViewer(for: url)
    }

    /// 参照クリック由来のオープン。
    func openViewer(
        for url: URL, disposition: OpenDisposition, placement: NewTabPlacement, relativeTo sourceWindow: NSWindow?
    ) {
        documentOpener.openViewer(
            for: url, disposition: disposition, placement: placement, relativeTo: sourceWindow
        )
    }

    @objc func showOpenPanel() {
        documentOpener.presentOpenPanel()
    }

    @objc func newWindowForTab(_ sender: Any?) {
        windowManager.blankTabs.open(relativeTo: (sender as? NSWindow) ?? NSApp.keyWindow)
    }

    func openFilesInTabs(_ urls: [URL], relativeTo window: NSWindow) {
        documentOpener.openInTabs(urls, relativeTo: window)
    }

    /// Help > Visit Website。配布サイトをブラウザで開く。
    @objc func openHelp(_ sender: Any?) {
        NSWorkspace.shared.open(AppLinks.help)
    }

    /// Help > GitHub Issues。不具合報告・要望の受け口をブラウザで開く。
    @objc func openGitHubIssues(_ sender: Any?) {
        NSWorkspace.shared.open(AppLinks.issues)
    }

    @objc func showAbout(_ sender: Any?) {
        panels.toggle(.about)
    }

    /// Help > 機能説明。
    @objc func showFeatureOverview(_ sender: Any?) {
        panels.toggle(.featureOverview)
    }

    /// Help > キーボードショートカット。
    @objc func showKeyboardShortcuts(_ sender: Any?) {
        panels.toggle(.keyboardShortcuts)
    }

    /// Help > AI コーディングエージェント連携。
    @objc func showAIIntegration(_ sender: Any?) {
        panels.toggle(.aiIntegration)
    }

    /// Help > OSS 謝辞。
    @objc func showOSSLicenses(_ sender: Any?) {
        panels.toggle(.ossLicenses)
    }

    @objc func checkForUpdates(_ sender: Any?) {
        updater.checkForUpdates(sender)
    }

    /// メニューの「Install 'befold' command in PATH」。
    @objc func installCLI(_ sender: Any?) {
        CLIShimCoordinator.install()
    }

    /// View > Show/Hide Hidden Files(⌘⌃H)。アクティブウィンドウの不可視ファイル表示を切り替える。
    @objc func toggleHiddenFiles(_ sender: Any?) {
        applySidebarDisplayChange(.toggleHiddenFiles)
    }

    /// View > Show Changed Files Only(⌘⌃G)。アクティブウィンドウの絞り込みを切り替える。
    @objc func toggleChangedFilesOnly(_ sender: Any?) {
        applySidebarDisplayChange(.toggleChangedFilesOnly)
    }

    /// View > サイドバーをツリー表示(⌃⌘T)。アクティブウィンドウの表示形式を切り替える。
    @objc func toggleSidebarTreeLayout(_ sender: Any?) {
        applySidebarDisplayChange(.toggleLayoutMode)
    }

    /// サイドバー表示 4 値はいずれも窓ごとのライブ値なので、届けるのは操作対象の窓 1 つだけ
    /// (ADR 0002「窓の状態」)。窓が無いときは何もしない——`validateMenuItem` が同じ判定で
    /// 項目を無効化しているため、通常この経路は選べない。
    /// メニュー項目のセレクタ ↔ サイドバー表示の変更の対応表。**有効判定と実行が同じ表を見る。**
    /// 別々に列挙すると、項目を足したときに片方だけが対応して静かにずれる。
    private static func sidebarChange(for action: Selector) -> SidebarDisplayChange? {
        switch action {
        case #selector(toggleHiddenFiles(_:)): .toggleHiddenFiles
        case #selector(toggleChangedFilesOnly(_:)): .toggleChangedFilesOnly
        case #selector(toggleSidebarTreeLayout(_:)): .toggleLayoutMode
        default: nil
        }
    }

    private func applySidebarDisplayChange(_ change: SidebarDisplayChange) {
        ActiveViewerProvider.fromMainWindow()?.sidebar.applyDisplayChange(change)
    }

    /// App > Settings…(⌘,)。単一インスタンスで、
    /// 最前面なら閉じ、そうでなければ開く/前面化するトグル動作にする。
    @objc func showSettings(_ sender: Any?) {
        panels.toggle(.settings)
    }

    /// Bookmarks > ブックマークを編集…。設定と同じ単一インスタンスのトグル動作。
    @objc func showBookmarkManager(_ sender: Any?) {
        panels.toggle(.bookmarks)
    }

    /// File > Quick Open(⌘P)。パス入力と fuzzy 検索のパネルを開く。
    @objc func showQuickOpen(_ sender: Any?) {
        quickOpen.toggle()
    }
}

// MARK: - NSMenuItemValidation

extension AppDelegate: NSMenuItemValidation {
    /// サイドバー表示 3 項目のチェック状態は**アクティブウィンドウの現在値**を映す
    /// (窓ごとのライブ値なので、保存された既定値を映すと前面の窓と食い違う / TASK-480.3)。
    /// 窓が 1 枚も無ければ操作対象が決まらないため項目ごと無効化する。
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action, let change = Self.sidebarChange(for: action) else {
            return true
        }
        let controller = ActiveViewerProvider.fromMainWindow()
        let model = controller?.fileListModel
        let state = SidebarDisplayMenuState(
            activeWindow: model?.display.settings,
            canFilterChangedFiles: model?.canFilterChangedFiles ?? false,
            allowsSidebar: controller?.kind.allowsSidebar ?? false
        )
        switch change {
        case .toggleHiddenFiles:
            menuItem.title = state.hidesHiddenFiles
                ? String(localized: "menu.view.hideHiddenFiles", bundle: .l10n)
                : String(localized: "menu.view.showHiddenFiles", bundle: .l10n)
        case .toggleChangedFilesOnly:
            menuItem.state = state.checksChangedFilesOnly ? .on : .off
        case .toggleLayoutMode:
            menuItem.state = state.checksTreeLayout ? .on : .off
        case .setSortOrder:
            break
        }
        // 有効判定は状態側が持つ。ここで項目ごとの条件を書かない(TASK-537)。
        return state.isEnabled(for: change)
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: @preconcurrency UNUserNotificationCenterDelegate {
    /// befold 自身がフォアグラウンドの起動直後に通知を出すため、既定の抑制を解除してバナー表示させる。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }
}
