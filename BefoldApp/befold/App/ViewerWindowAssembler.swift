import AppKit
import BefoldKit
import SwiftUI

/// ビューアウィンドウの部品を作り、配線を張る組み立て役。
///
/// `ViewerWindowController` の init が踏む各工程の**中身**だけをここへ集める。
/// **工程どうしの順序制約は init 側に残す**（例外は 1 つの関数の中で順序が完結する
/// `openInitialDocument` で、文書を開いて提示を始めるまでをまとめて持つ）（順序をここへ束ねると、init を読んでも
/// ウィンドウ生成手順が追えなくなる）。したがってここに置く関数はどれも
/// 「呼ばれた時点の状態だけを見て 1 つの部品を作る / 1 本の配線を張る」形にしてある。
///
/// コントローラを引数で受ける関数は、生成物のクロージャがコントローラを弱参照で
/// 捕捉するためのもの。組み立て役自身は状態を持たない（インスタンス化しない enum）。
@MainActor
enum ViewerWindowAssembler {
    // MARK: - super.init より前に呼べる部品

    /// サイドバーへ渡す git 状態の取得クロージャを作る。
    static func makeSidebarGitReader(
        fileIndex: any GitFileIndexing,
        statusStore: GitStatusStore
    ) -> any SidebarGitReading {
        SidebarGitReader(fileIndex: fileIndex, statusStore: statusStore)
    }

    /// サイドバー（一覧・選択同期・フォルダ移動）のナビゲータを作る。
    /// コントローラの `super.init` より前に呼ぶため、self を要らない形にしてある。
    /// 窓の最初の文書を開くまでの一連の配線。順序に意味があるのでここへ寄せる。
    ///
    /// 1. 起点の窓が同じフォルダを列挙済みなら、その結果を出発点にする(TASK-532)
    /// 2. サイドバー一覧を埋める(列挙はメインアクター外で走る)。引き継ぎが効いて
    ///    いれば同じ結果が返り、applyRows のガードが反映ごと畳む
    /// 3. 読み込みのコールバックを配線してから開く(開いた直後の通知を取り落とさない)。
    ///    文書を持たずに開いた窓は、配線だけ済ませて開かない(最初の切替が `openDocument` を呼ぶ)
    /// 4. 提示を始める(オープン契機)。CLI の上書きを当て、指定が無ければ記憶済みの表示モードを
    ///    復元してから、倍率とスクロール位置の保存値を読む(表示モードのキーから引くため、この順)
    ///
    /// 提示開始の順序はこの関数の中で完結するので、init の工程順とは独立している
    /// (init はこの 1 呼び出しを生成手順の最後に置くだけ)。
    static func openInitialDocument(
        for controller: ViewerWindowController, at fileURL: URL?,
        adopting initialListing: SidebarListingSeed?,
        expanding initialExpansion: [String: URL],
        overrides cliOverrides: CLIDisplayOverrides
    ) {
        controller.sidebar.attach(
            to: controller, adopting: initialListing, expanding: initialExpansion
        )
        controller.sidebar.refreshFileList()
        wireStoreCallbacks(for: controller)
        // 文書無しの窓は最初の切替で提示を始める。比較基準(git 状態にも効く)だけはここで当てる。
        guard let fileURL else {
            controller.applyCLIDisplay(cliOverrides)
            return
        }
        controller.documentPresenter.openDocument(fileURL)
        // クリック時解決(pathResolver)の git 追跡ファイル索引を先読みしておく。
        controller.references.coordinator.warm(forFileAt: fileURL)
        // 直接開いた場合も、切替(performFileSwitch)と同じく保存済みのソース表示モードを復元する。
        // CLI から --source/--preview/--diff が指定された場合はそちらを優先し、保存値は書き換えない(この起動限りの上書き)。
        // 上書きの適用は applyCLIDisplay に寄せる。既に開いているウィンドウを指定して
        // 開き直した経路(ViewerWindowManager.openViewer)と同じ降格規則を通すため。
        controller.applyCLIDisplay(cliOverrides)
        if cliOverrides.mode == nil {
            controller.documentPresenter.applyRestoredDisplayMode(for: fileURL)
        }
        // 提示開始(オープン)。倍率とスクロール位置の保存値を読むのはここと performFileSwitch だけ。
        // 表示モードのキーから引くため、applyDisplayMode の後に呼ぶこと。
        controller.beginPresentingDocument(at: fileURL)
        controller.sidebar.recordHistory()
    }

    /// ツールバーを作って取り付ける。**種別が持たないなら作らない**(TASK-593.2)。
    ///
    /// 隠すのではなく作らないのが要点。ツールバーを残したまま隠すと
    /// `.system(.toggleSidebar)` が生きていて、サイドバーを開く経路が 1 つ増える。
    ///
    /// 生成・デリゲート設定・取り付けの順序制約は `ViewerToolbarController.init` の中に
    /// 閉じているので、ここが持つのは「作るかどうか」だけ。
    static func makeToolbarController(
        for controller: ViewerWindowController, on window: NSWindow
    ) -> ViewerToolbarController? {
        guard controller.kind.hasToolbar else { return nil }
        return ViewerToolbarController(window: window, host: controller, hasSidebar: controller.kind.allowsSidebar)
    }

    /// 起点のフォルダーは開き方(`ViewerWindowOpening.sidebarDirectory`)だけが決める。
    /// - Parameter shared: 上位フォルダー移動の上限(`home`)と表示 4 値の既定値を読む。
    static func makeSidebarNavigator(
        opening: ViewerWindowOpening, shared: ViewerWindowDependencies,
        git: any SidebarGitReading, overrides: SidebarDisplayOverrides
    ) -> SidebarNavigator {
        // 初期一覧は空で始め、attach 直後の refreshFileList()（非同期の DirectoryLister.listingAsync）に
        // 埋めさせる。ウィンドウ生成時だけ同期列挙する経路を持たないことで、ネットワーク
        // ボリューム上のフォルダでもウィンドウ表示がディレクトリ列挙を待たない。
        SidebarNavigator(
            currentDirectory: opening.sidebarDirectory(home: shared.home),
            entries: [], selection: opening.documentURL, home: shared.home,
            displayDefaults: shared.displayDefaults.binding(), overrides: overrides, git: git,
            gitIndexHub: shared.gitIndexWatchHub
        )
    }

    /// その原点に既に別のビューアウィンドウが居るか。
    ///
    /// `ViewerWindowChrome` は他の窓の存在を知らない設計なので、初期フレームの重なり回避に
    /// 使う判定はここが供給する。「ビューアウィンドウかどうか」を知っているのはこちら側。
    static func isOriginOccupiedByAnotherViewer(excluding window: NSWindow) -> (NSPoint) -> Bool {
        { origin in
            NSApp.windows.contains { other in
                other !== window
                    && other.isVisible
                    && other.windowController is ViewerWindowController
                    && other.frame.origin == origin
            }
        }
    }

    // MARK: - コントローラを要る部品

    /// WebView 操作系メニューアクション（ズーム・印刷・検索・スクロール位置保存）の実処理を作る。
    static func makeWebViewCommands(
        for controller: ViewerWindowController
    ) -> DocumentCommandController {
        DocumentCommandController(
            // WKWebView と JS の詳細は adapter に閉じ（ADR 0002 段 4）、どの面へ届けるかの
            // 決定は束（DocumentSurfaces）に閉じる（TASK-564.6）。
            surfaces: controller.surfaces,
            zoomStore: controller.zoomStore,
            // 現在 URL は rename/switch で書き換わる。窓と同じ source を渡し、旧値を捕捉しない。
            source: controller.source,
            onZoomChanged: { [weak controller] zoom in controller?.store.zoom = zoom },
            onScrollPositionSaved: { [weak controller] position, url, mode in
                controller?.applySavedScrollPositionToLiveValue(position, for: url, mode: mode)
            },
            // 実行可否は capabilities に集約する（ADR 0002）。フォルダー一覧を表示している間も
            // WKWebView は背後に生き続けるため、見えていない文書への操作はここで止まる。
            capabilities: { [weak controller] in controller?.capabilities ?? .none }
        )
    }

    /// サイドバー（ファイル一覧）とコンテンツ（WebView/フォルダー一覧）を並べる split view controller を組み立てる。
    ///
    /// 生成した split view controller は `controller.sidebarCollapsible` にも設定する
    /// （CLI の `--sidebar` / `--no-sidebar` 適用が後から参照するため）。
    static func makeSplitViewController(
        for controller: ViewerWindowController, openingFileType: FileType?,
        sidebarCollapsed: any WindowDefaultRecording<Bool>, contentOverride: (() -> AnyView)?
    ) -> NSViewController {
        let onSelectFile: (URL) -> Void = { [weak controller] url in controller?.switchFile(to: url) }
        let onNavigateToFolder: (URL) -> Void = { [weak controller] url in controller?.navigateToFolder(url) }
        let content: AnyView = contentOverride?() ?? AnyView(ViewerContentView(
            store: controller.store,
            isRequestLanded: { [weak source = controller.source] in source?.isRequestLanded ?? false },
            // 開く対象の種別。PDF なら WKWebView を作らずに始める(TASK-564.7)。
            // 文書を持たずに開いた窓は nil で、最初の文書が着地するまで作らない(TASK-944.1)。
            // 窓の組み立て中はまだ何も開いていない(open は組み立ての最後)ので、開く予定の URL から導く。
            openingFileType: openingFileType,
            findOptionsPreference: controller.findOptionsPreference,
            headingJump: controller.headingJump,
            codeFontFamily: controller.codeFontPreference.fontFamily,
            codeFontSizePoints: controller.codeFontPreference.fontSizePoints,
            csvGrouping: controller.csvNumberFormatPreference.grouping,
            csvNegativeStyle: controller.csvNumberFormatPreference.negativeStyle,
            fileListModel: controller.fileListModel,
            presentationIntent: controller.presentationIntent,
            rendererDelegate: WeakRendererDelegate(controller),
            onSelectFile: onSelectFile,
            onNavigateToFolder: onNavigateToFolder,
            webViewProxy: controller.surfaces.web,
            pdfFind: controller.surfaces.pdfFind,
            pdfViewProxy: controller.surfaces.pdf,
            pdfPageIndicator: controller.surfaces.pdfPageIndicator,
            pdfActions: PDFSurfaceActions(
                // 面の中で完結する倍率操作の受け口。届いた倍率の扱い(ライブ値と保存値)は
                // JS 由来の倍率通知と同じ 1 箇所へ寄せる。
                onZoomChanged: { [weak controller] zoom in
                    guard let controller, let url = controller.fileURL else { return }
                    controller.documentPresenter.recordZoomChange(zoom, for: url)
                },
                // 回転はコマンド経路を通す(可否の判断は capabilities が持つ)。
                // ライブ値への追随まで presenter が持つ(#742)。
                onRotate: { [weak controller] degrees in
                    controller?.documentPresenter.rotate(byDegrees: degrees)
                }
            ),
            diffDisplayPreference: controller.diffDisplayPreference
        ))
        let splitViewController = makeSidebarSplit(
            sidebar: FileListView(model: controller.fileListModel, delegate: controller), content: content,
            initialCollapsed: controller.initialSidebarCollapsed, allowsSidebar: controller.kind.allowsSidebar,
            sidebarCollapsed: sidebarCollapsed
        )
        controller.sidebarCollapsible = splitViewController
        return splitViewController
    }

    /// サイドバーとコンテンツを並べる split view。文書タブと空タブが共有する。
    /// **開閉の記録とフォーカスの配線はここ 1 箇所に置く。** 片方だけを直すと、開閉の記録や
    /// 畳んだときの後始末(TASK-563)が窓の種類によってずれる。
    ///
    /// - 開閉は利用者の操作だけを記録する(記録しない開閉は `setSidebarCollapsed`)
    /// - 開いたら表へフォーカスを移す(task-118)
    /// - 畳んだら保留中のフォーカス要求を捨てる。保留のまま残すと「開いた要求が、閉じた後に
    ///   成立する」形になる(TASK-563)
    ///
    /// 一覧は組み立て済みの `FileListView` で受ける。モデルと受け手を別々に受けると、別の窓の
    /// モデルと受け手を組み合わせられてしまう。
    static func makeSidebarSplit<Content: View>(
        sidebar: FileListView, content: Content,
        initialCollapsed: Bool, allowsSidebar: Bool, sidebarCollapsed: any WindowDefaultRecording<Bool>
    ) -> ViewerSplitViewController<FileListView, Content> {
        let model = sidebar.model
        return ViewerSplitViewController(
            sidebar: sidebar,
            content: content,
            initialCollapsed: initialCollapsed,
            allowsSidebar: allowsSidebar,
            onCollapsedChange: { collapsed in sidebarCollapsed.record(collapsed) },
            // モデルは組み立て時に捕まえる。文書タブ・空タブとも navigator とモデルが `let` で差し替わらない前提。
            onSidebarDidReveal: { [weak model] in model?.tableFocuser.focus() },
            onSidebarDidHide: { [weak model] in model?.tableFocuser.cancelPendingFocus() }
        )
    }

    // MARK: - 配線

    /// この窓が要るイベントモニタを作って取り付ける。開始まで済ませる。**停止は
    /// windowWillClose が 1 箇所でまとめて行う**（`ViewerWindowController+WindowDelegate.swift`）。
    ///
    /// 取り付けを 1 本にまとめてあるのは、モニタを足したときに「作ったが取り付けていない」
    /// 経路をコントローラの init 側に作らせないため。
    static func wireEventMonitors(for controller: ViewerWindowController, on window: NSWindow) {
        controller.swipeMonitor = makeSwipeMonitor(for: controller, on: window)
        controller.slideKeyMonitor = makeSlideKeyMonitor(for: controller, on: window)
    }

    /// 二本指スワイプによるファイル履歴ナビゲーション検知を作る。
    private static func makeSwipeMonitor(
        for controller: ViewerWindowController, on window: NSWindow
    ) -> SwipeHistoryMonitor {
        let monitor = SwipeHistoryMonitor(window: window) { [weak controller] offset in
            controller?.navigateHistory(by: offset)
        }
        monitor.start()
        return monitor
    }

    /// スライド窓の前後移動キー検知を作る。**種別が持たないなら作らない**(TASK-593.3)。
    /// 開始まで済ませて返す。停止は `swipeMonitor` と同じく windowWillClose が行う。
    ///
    /// 隣の解決とファイルを開く経路はどちらも通常窓と同じものを通す
    /// （`FileListSnapshot.nextFile(after:)` と `switchFile(to:)`）ので、
    /// ここが持つのは「どの動作をどの呼び出しへ写すか」だけ。
    private static func makeSlideKeyMonitor(
        for controller: ViewerWindowController, on window: NSWindow
    ) -> SlideKeyMonitor? {
        guard controller.kind == .slide else { return nil }
        let monitor = SlideKeyMonitor(window: window) { [weak controller] action in
            controller?.moveToAdjacentFile(action)
        }
        monitor.start()
        return monitor
    }

    /// 提示対象（文書 / フォルダー一覧）が入れ替わったときの追随を配線する。
    ///
    /// ツールバーの view ベースアイテムは validate を通らないため、提示対象が
    /// 変わったら明示的に再同期する（ADR 0002）。フォルダー一覧へ切り替わったときは
    /// キー入力の宛先も一覧へ移す（背後の見えない文書がキーを受け取り続けるのを防ぐ）。
    ///
    /// タイトルとプロキシアイコンもここで追随させる。ファイル URL が動く契機
    /// （生成・切替・リネーム）だけを見ていると、フォルダー一覧へ切り替わったときは
    /// URL が動かないため直前のファイル名が残る（TASK-469）。導出規則そのものは
    /// `ViewerWindowChrome.applyURL` の 1 箇所にあり、ここは契機を足すだけ。
    static func wirePresentationTargetChange(for controller: ViewerWindowController) {
        controller.presentationIntent.onChange = { [weak controller] in
            guard let controller else { return }
            controller.refreshUIState()
            controller.applyURLToWindow(controller.fileURL)
            if controller.isPreviewingFolder { controller.fileListModel.tableFocuser.focus() }
        }
    }

    /// DocumentSource からの通知（ファイル消失・rename・再読込）をウィンドウ側の処理へ繋ぐ。
    static func wireStoreCallbacks(for controller: ViewerWindowController) {
        controller.source.onFileGone = { [weak controller] in
            controller?.window?.close()
        }
        controller.source.onFileRenamed = { [weak controller] oldURL, newURL in
            controller?.handleRename(from: oldURL, to: newURL)
        }
        controller.source.onContentReloaded = { [weak controller] in
            controller?.refreshUIState()
            // 表示中ファイルの保存に git バッジを追従させる。作業ツリーの編集は
            // `.git/index` を動かさないため index 監視では拾えず、ここが唯一の契機になる。
            // 再読込は FileWatcher のデバウンス後に 1 回来るので、連打にはならない。
            // 差分はここでは呼ばない。git 状態が反映された時点（gitContextDidChange）で
            // 取り直すことで、バッジの全契機に差分が自動的に追従する（TASK-330）。
            controller?.sidebar.refreshGitStatuses()
        }
    }
}
