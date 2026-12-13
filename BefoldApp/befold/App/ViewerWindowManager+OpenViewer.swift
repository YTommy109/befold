import AppKit
import BefoldKit

/// ビューアウィンドウを開く経路。新規ウィンドウの生成と、既に開いているウィンドウの
/// 前面化はどちらもここへ集約する(CLI の表示オプションが効く経路を 1 つに揃えるため)。
extension ViewerWindowManager {
    /// 指定 URL のファイルをビューアウィンドウで開く。
    /// 同じファイルが既に開かれている場合は既存ウィンドウを前面に表示する。
    ///
    /// CLI 由来の表示オーバーライドは `options` ごとそのまま受け取る。呼び出し側で
    /// フィールドを手写しして渡すと、`CLIOpenOptions` にオプションを足したときに
    /// 特定経路(セッション復元など)だけ転送漏れする。
    ///
    /// 戻り値は、この呼び出しが対象としたコントローラ(新規生成、または前面化した既存)。
    /// 開けなかった場合は nil。`controllers` は 1 パスに複数のコントローラを持ちうる
    /// 多重マップなので、呼び出し直後に `window(forPath:)` で引き直すと**別のウィンドウ**を
    /// 掴む(TASK-415)。開いたウィンドウに続けて触る呼び出し元はこの戻り値を使うこと。
    ///
    /// `tabPlacement` は `.newTab` のときだけ意味を持つ(TASK-611)。既定を `.end` にしてあるのは
    /// `.currentTab` の呼び出し元が多く、置き場所が無意味な呼び出しに値を書かせないため。
    /// `.newTab` を渡す経路は `openFileElsewhere` クロージャの型で置き場所の指定を強制している。
    @discardableResult
    func openViewer(
        for url: URL,
        options: CLIOpenOptions = CLIOpenOptions(),
        disposition: OpenDisposition = .currentTab,
        relativeTo sourceWindow: NSWindow? = nil,
        tabPlacement: NewTabPlacement = .end,
        forceSidebarVisible: Bool = false
    ) -> ViewerWindowController? {
        guard fileReader.fileExists(at: url) else {
            // 新規オープン時点ではまだ親ウィンドウが無いため over: nil でモーダル表示する。
            presentFileNotFound(url, removeBookmarkAction(for: url))
            return nil
        }

        // 起点の窓の種別で disposition を解釈し直す(TASK-615)。**引数を shadow するのが要点**で、
        // 以降の再利用判定・タブ結合・選択はすべてこの値を見る(元の要求へは触れなくなる)。
        let origin = ViewerWindowOpenPolicy.resolveOrigin(
            disposition,
            relativeTo: sourceWindow,
            isOpen: containsOpenWindow
        )
        let sourceWindow = origin.sourceWindow
        // 文書の無い窓を起点にした要求は、その窓の中で開く(TASK-944.2)。
        if let host = ViewerWindowOpenPolicy.documentlessHost(origin.disposition, relativeTo: sourceWindow) {
            host.switchFile(to: url)
            ViewerDisplayOptionsApplier.apply(options, to: host, forceSidebarVisible: forceSidebarVisible)
            NSApp.activate()
            host.focusWindow()
            return host
        }
        let disposition = ViewerWindowOpenPolicy.effectiveDisposition(origin.disposition, relativeTo: sourceWindow)
        // 先の要求が起点に文書を入れていた(`.currentTab` を新しいタブへ読み替えた)。利用者が選んだ
        // 文書なので、起点の直後に置いて手前に出す。
        let landsBesideSource = origin.disposition == .currentTab && disposition == .newTab

        let key = url.normalizedPathKey
        // 既存ウィンドウを再利用できる条件は disposition ごとに reusableController が決める。
        // 再利用時の前面化・タブ選択・表示オプション適用はこの 1 ブロックへ集約する。
        if let existing = ViewerWindowOpenPolicy.reusableController(
            from: controllers[key] ?? [], disposition: disposition, relativeTo: sourceWindow
        ) {
            // 開き直しは同じ URL への切り替えとして扱い、本文に文書を出すのを最優先にする
            // (ADR 0013)。フォルダー一覧を出していた窓でも、ここで文書の提示へ戻る。
            existing.switchFile(to: url)
            // 表示オプションの適用規則は ViewerDisplayOptionsApplier に一本化してある。
            // 前面化(activate / focusWindow)は開く経路の責務なのでここに残す。
            ViewerDisplayOptionsApplier.apply(
                options, to: existing, forceSidebarVisible: forceSidebarVisible
            )
            NSApp.activate()
            existing.focusWindow()
            if let window = existing.window {
                ViewerTabGrouping.selectTab(window)
            }
            return existing
        }

        // 起点の窓が同じフォルダを列挙済みなら、その結果を新しい窓の出発点にする
        // (TASK-532)。一覧は disposition では絞らない——新規タブでも新規ウィンドウでも、
        // 同じ一覧を出すなら空から作り直す理由が無い。開閉だけはタブに限って引き継ぐ。
        let seed = SidebarInheritance.seed(from: sourceWindow, opensAsTab: disposition == .newTab)
        let controller = makeController(
            opening: .document(url), options: options, forceSidebarVisible: forceSidebarVisible,
            kind: disposition == .slide ? .slide : .viewer,
            inheriting: seed
        )
        register(controller, forKey: key)
        controller.delegate = sessionSync
        NSApp.activate()
        // タブ結合と表示の順序は ViewerTabGrouping.present が持つ(先に表示すると
        // タブへ畳まれる中間状態が 1 フレーム見える: TASK-529)。
        // 新しいタブは背面で開き、表示も焦点も起点に留める(Safari の cmd+クリックと同じ。TASK-611)。
        ViewerTabGrouping.present(
            controller.window, asTabOf: disposition == .newTab ? sourceWindow : nil,
            placement: landsBesideSource ? .afterSource : tabPlacement,
            select: landsBesideSource || disposition != .newTab
        ) {
            controller.showWindow(nil)
        }
        sessionSync.noteOpened(url, in: controller)
        recentRepositories.recordIfNeeded(for: url, controller: controller)
        return controller
    }

    /// 見つからなかったファイルがブックマーク済みなら、それを外す操作を返す(でなければ nil)。
    /// ブックマークは「該当ファイルを開いてトグルオフする」でしか外せないため、開けなくなった
    /// ファイルはこの経路が唯一の個別の外し口になる(issue #485)。
    private func removeBookmarkAction(for url: URL) -> (() -> Void)? {
        guard shared.bookmarkStore.isBookmarked(url) else { return nil }
        return { [bookmarkStore = shared.bookmarkStore] in bookmarkStore.remove(url) }
    }

    /// 文書の無い窓(`DocumentlessWindows`)の生成と delegate の配線。台帳への登録は呼び出し側が行う。
    func makeDocumentlessController(
        opening: ViewerWindowOpening, options: CLIOpenOptions, inheriting seed: SidebarInheritance.Seed
    ) -> ViewerWindowController {
        // フォルダーを開いた窓はサイドバーを出して始める(`--no-sidebar` が優先。文書の窓と同じ解決順)。
        let controller = makeController(
            opening: opening, options: options, forceSidebarVisible: opening.initialTarget.folderURL != nil,
            kind: .viewer, inheriting: seed
        )
        controller.delegate = sessionSync
        return controller
    }

    /// 新規ウィンドウのコントローラを、初期表示状態(サイドバー開閉・ウィンドウ枠)を
    /// 解決したうえで生成する。共有依存の渡し先はここ 1 箇所で、渡し忘れれば
    /// コンパイルが落ちる(既定値を持たない引数として受けている)。
    private func makeController(
        opening: ViewerWindowOpening, options: CLIOpenOptions, forceSidebarVisible: Bool,
        kind: ViewerWindowKind, inheriting seed: SidebarInheritance.Seed
    ) -> ViewerWindowController {
        // 解決の規則は ViewerWindowOpenPolicy が持つ(純粋な判定)。ここでは記憶へ書き戻さない。
        // 書くのは利用者の開閉操作だけ(ADR 0002「窓の状態」)で、スライド窓は toggleSidebar が
        // no-op になることで構造的に届かない。
        let initialSidebarCollapsed = ViewerWindowOpenPolicy.initialSidebarCollapsed(
            kind: kind, showSidebar: options.showSidebar, forceSidebarVisible: forceSidebarVisible,
            sourceCollapsed: seed.sidebarCollapsed,
            remembered: shared.sidebarCollapseDefaults.savedValue
        )
        // 寸法はアプリ全体で 1 個。**ここで書き戻さない**——かつては解決結果をファイルへ
        // 書き戻しており、一度開いたファイルが自分の古い値に固定されていた(TASK-583)。
        // 再起動時に窓ごとの寸法を戻すのは SessionRestorer の仕事。
        let initialFrameDescriptor = windowFrame.lastUserAdjustedFrameDescriptor(for: kind)

        return ViewerWindowController(
            opening: opening,
            shared: shared,
            diffLoader: diffLoader,
            gitFileIndex: gitFileIndex,
            gitStatusStore: gitStatusStore,
            initialSidebarCollapsed: initialSidebarCollapsed,
            kind: kind,
            initialFrameDescriptor: initialFrameDescriptor,
            initialSortOrder: options.sortOrder != nil ? options.viewerSortOrder : nil,
            initialShowHiddenFiles: options.showHiddenFiles,
            inheriting: seed,
            showLineNumbersOverride: options.showLineNumbers,
            cliOverrides: CLIDisplayOverrides(options),
            store: makeStore?(),
            makeContentView: makeContentView,
            openFileElsewhere: { [weak self] in
                self?.openElsewhere($0, disposition: $1, placement: $2, relativeTo: $3)
            }
        )
    }

    /// サイドバーの「新しいタブ/ウィンドウで開く」の振り分け。フォルダーならその一覧の窓
    /// (`DocumentlessWindows.openFolder`)、ファイルなら文書の窓を開く。種別はファイルシステムの事実で決める。
    func openElsewhere(
        _ url: URL, disposition: OpenDisposition, placement: NewTabPlacement, relativeTo sourceWindow: NSWindow?
    ) {
        guard fileReader.isDirectory(at: url) else {
            openViewer(for: url, disposition: disposition, relativeTo: sourceWindow, tabPlacement: placement)
            return
        }
        documentless.openFolder(url, options: CLIOpenOptions(), disposition: disposition, relativeTo: sourceWindow)
    }
}
