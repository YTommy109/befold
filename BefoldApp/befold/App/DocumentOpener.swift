import AppKit
import BefoldKit

/// URL をビューアウィンドウで開く唯一の入口。
///
/// 「開く」要求は CLI・Recent メニュー・Dock へのドロップ・参照クリック・ファイル選択パネル・
/// Quick Open と入口が多い。解決(実 FS アクセス)と逐次化の作法をここへ集約し、
/// 呼び出し側は経路を問わず同じ順序保証を受け取る。
@MainActor
final class DocumentOpener {
    private let windowManager: ViewerWindowManager
    private let activeViewer: ActiveViewerProvider.Provide
    /// 文書の無い窓を起点にした直前の要求。解決はファイルごとに時間が違うので、続けて選ぶと後の要求が
    /// 先に開いて窓を奪う。文書の無い窓を起点にする要求(UI からのオープン・ドロップ・パネル)だけを
    /// 選んだ順に開く: 最初の 1 件がその窓に入り、残りは新しいタブになる(TASK-944.2)。
    /// 起点に文書があれば待たない(遅いボリュームの解決で他の要求を止めない)。
    private var lastDocumentlessOpen: Task<Void, Never>?

    /// 文書の無い窓を起点にする要求を、前の要求の後に並べる。判定は要求の時点で行う。先の要求は
    /// 解決を待つ間は窓に文書を入れないので、その間に届いた要求は必ず並ぶ。
    private func enqueueDocumentlessOpen(
        from sourceWindow: NSWindow?, _ work: @escaping @MainActor () async -> Void
    ) -> Task<Void, Never> {
        guard ViewerWindowOpenPolicy.isDocumentless(sourceWindow) else { return Task { await work() } }
        let previous = lastDocumentlessOpen
        let opening = Task {
            await previous?.value
            await work()
        }
        lastDocumentlessOpen = opening
        return opening
    }

    /// - Parameters:
    ///   - windowManager: ウィンドウ生成先。全ウィンドウで共有する 1 個を渡す
    ///     (既定値を持たせない。渡し忘れがコンパイルエラーにならず別インスタンスになるため)。
    ///   - activeViewer: ファイル選択パネルの初期ディレクトリを決めるための現在のビューア。
    init(windowManager: ViewerWindowManager, activeViewer: @escaping ActiveViewerProvider.Provide) {
        self.windowManager = windowManager
        self.activeViewer = activeViewer
    }

    /// Open Recent・ブックマーク・DocumentController など、記憶済みのリストから開く入口。
    ///
    /// 既にどこかの窓で開いていればその窓を前面に出す(手前が文書の窓でも文書の無い窓でも同じ結果に
    /// する。文書の無い窓は残す)。手前が ⌘N の窓のときだけは、探すのを同じ窓のタブに限る
    /// (`ViewerWindowOpenPolicy.existingWindowScope`)。開いていなければ手前の文書の無い窓で開く。ディレクトリが渡された
    /// 場合は、同じ一覧を出している窓があれば前面に出し、無ければその一覧を出す窓を開く(ファイルは開かない)。拡張子を問わずウィンドウは開かれ、未対応の内容
    /// ならビューア側でプレースホルダー表示する。フォーカスは本文へ移さない(本文へ移す
    /// Quick Open と CLI はそれぞれ `openInActiveTab` と `openPaths` を通る)。
    @discardableResult
    func openViewer(for url: URL) -> Task<Void, Never> {
        openFromInterface(url, focusesContent: false, prefersExistingWindow: true)
    }

    /// Quick Open の入口(手前に窓が無いとき)。手前のタブで開く。
    @discardableResult
    func openInActiveTab(_ url: URL) -> Task<Void, Never> {
        openFromInterface(url, focusesContent: true, prefersExistingWindow: false)
    }

    private func openFromInterface(_ url: URL, focusesContent: Bool, prefersExistingWindow: Bool) -> Task<Void, Never> {
        // 起点にするのは文書の無い窓だけ。文書の窓からの要求は起点を持たない(新しい窓・既存の窓)。
        let documentlessWindow = ViewerWindowOpenPolicy.documentlessWindow(of: activeViewer())
        let existingScope = prefersExistingWindow
            ? ViewerWindowOpenPolicy.existingWindowScope(from: documentlessWindow) : nil
        return enqueueDocumentlessOpen(from: documentlessWindow) { [self] in
            await openViewer(
                for: url, options: CLIOpenOptions(), relativeTo: documentlessWindow, focusesContent: focusesContent,
                existingScope: existingScope
            )
        }
    }

    /// 参照クリック由来のオープン。disposition/relativeTo をそのまま ViewerWindowManager へ通す。
    func openViewer(
        for url: URL, disposition: OpenDisposition, placement: NewTabPlacement, relativeTo sourceWindow: NSWindow?
    ) {
        Task {
            await openViewer(
                for: url, options: CLIOpenOptions(),
                disposition: disposition, placement: placement, relativeTo: sourceWindow
            )
        }
    }

    /// CLI から渡されたパス群を、表示オプション付きでそれぞれ別ウィンドウに開く。
    /// 表示オプションはどれもパスを要する(`CLIOpenOptions.requiresPaths`)ので、パス無しの要求は何もしない。
    func openPaths(_ paths: [String], options: CLIOpenOptions) {
        // CLI で開いた窓は本文にフォーカスを置く（TASK-584）。サイドバーを操作して
        // 開いたわけではないので、本文に居るのが妥当。
        openSequentially(
            paths.map { URL(fileURLWithPath: $0) }, options: options,
            disposition: options.openDisposition, focusesContent: true
        )
    }

    /// 複数の URL を、渡された順にウィンドウが出るよう逐次に開く。
    /// タブを開く `openInTabs` と同じ `SequentialOpener` で逐次化する。1 件ずつ `openViewer(for:)` を呼ぶと
    /// 呼び出しごとに Task が張られ、解決(実 FS アクセス)の完了順でウィンドウ順序が入れ替わる。
    func openSequentially(
        _ urls: [URL], options: CLIOpenOptions = CLIOpenOptions(),
        disposition: OpenDisposition = .currentTab, focusesContent: Bool = false
    ) {
        guard !urls.isEmpty else { return }
        Task {
            await SequentialOpener.open(urls) {
                await openViewer(
                    for: $0, options: options, disposition: disposition, focusesContent: focusesContent
                )
            }
        }
    }

    /// ファイル選択パネルを表示し、選択されたファイルをビューアで開く。
    /// 初期ディレクトリは手前の窓が表示中のファイルのディレクトリか、文書が無ければサイドバーのフォルダ、
    /// 窓が無ければホームディレクトリを使う。
    func presentOpenPanel() {
        let controller = activeViewer()
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.directoryURL = ViewerWindowOpenPolicy.originDirectory(of: controller)
            ?? FileManager.default.homeDirectoryForCurrentUser
        // 手前が文書の無い窓なら、選んだ文書をその窓とそのタブへ開く。
        let documentlessWindow = ViewerWindowOpenPolicy.documentlessWindow(of: controller)
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            if let documentlessWindow {
                // パネルの表示中に窓が閉じても文書が入っても、行き先は openViewer の入口が決める。
                self?.openInTabs(panel.urls, relativeTo: documentlessWindow)
                return
            }
            // 複数選択は選択順にウィンドウが出る必要がある。1 件ずつ openViewer(for:) を
            // 呼ぶと呼び出しごとに Task が張られ、順序が任意になる(openSequentially の doc)。
            self?.openSequentially(panel.urls)
        }
    }

    /// 選択順にタブを開き、最初の文書だけを選択する。起点に文書が無ければ最初の文書をその窓で開く。
    ///
    /// 閉じた起点の扱いは `openViewer` の入口(`ViewerWindowOpenPolicy.resolveOrigin`)が決める。
    /// ここが持つのは「残りをどこへまとめるか」だけで、最初の文書が既存の無関係な窓を再利用した
    /// ときは、その窓を残りの起点にしない。利用者はその窓を選んでいない(TASK-922)。
    @discardableResult
    func openInTabs(_ urls: [URL], relativeTo sourceWindow: NSWindow) -> Task<Void, Never> {
        enqueueDocumentlessOpen(from: sourceWindow) { [self] in
            var anchor = sourceWindow
            var selected: NSWindow?
            await SequentialOpener.open(urls) { url in
                let alreadyOpen = Set(windowManager.controllers.map(ObjectIdentifier.init))
                guard let opened = await openViewer(
                    for: url, options: CLIOpenOptions(),
                    disposition: ViewerWindowOpenPolicy.tabBatchDisposition(relativeTo: anchor), relativeTo: anchor,
                    allowsDirectories: false
                ), let window = opened.window else { return }
                if selected == nil {
                    selected = window
                    let reusedElsewhere = alreadyOpen.contains(ObjectIdentifier(opened))
                        && !ViewerTabGrouping.tabWindows(of: anchor).contains(window)
                    if !reusedElsewhere { anchor = window }
                    ViewerTabGrouping.selectTab(window)
                }
            }
            if let selected { ViewerTabGrouping.selectTab(selected) }
        }
    }

    /// ディレクトリ判定は実 FS の存在確認を伴い、ネットワークボリューム上ではウィンドウを
    /// 出す前に停止しうる。判定だけメインアクターの外へ逃がし、ウィンドウ生成は戻ってから行う。
    ///
    /// ディレクトリは中のファイルへ解決せず、その一覧を出す窓で開く(ADR 0013 決定 5)。
    /// ここを通る入口(CLI・Finder・Dock・Open Recent・開くパネル)はすべてこの扱いになる。
    /// 一覧の窓は文書を持たないので、戻り値は nil。
    @discardableResult
    private func openViewer(
        for url: URL, options: CLIOpenOptions,
        disposition: OpenDisposition = .currentTab, placement: NewTabPlacement = .end,
        relativeTo sourceWindow: NSWindow? = nil, focusesContent: Bool = false, allowsDirectories: Bool = true,
        existingScope: ViewerWindowOpenPolicy.OpenRequest? = nil
    ) async -> ViewerWindowController? {
        let isDirectory = await withBlockingWork { DirectoryLister.isDirectory(url) }
        if isDirectory {
            if allowsDirectories {
                windowManager.documentless.openFolder(
                    url,
                    options: options,
                    disposition: disposition,
                    relativeTo: sourceWindow
                )
            }
            return nil
        }
        // 探す範囲で既に開いていれば、起点の文書の無い窓に関わらず既存の窓を前面に出す。
        let existing = existingScope.flatMap { windowManager.hasReusableWindow(for: url, in: $0) ? $0 : nil }
        let request = existing ?? .init(disposition: disposition, sourceWindow: sourceWindow)
        // 解決を待つ間に起点が閉じた・文書が入った場合の行き先は、openViewer の入口が決める(TASK-917)。
        let controller = windowManager.openViewer(
            for: url, options: options, disposition: request.disposition,
            relativeTo: request.sourceWindow, tabPlacement: placement
        )
        if focusesContent { controller?.focusContentSurface(nil) }
        return controller
    }
}
