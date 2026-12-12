import AppKit
import BefoldKit

/// 文書を持たない窓(⌘T の空タブ・フォルダーの一覧を本文に出す窓)の台帳と、それを開く口。
/// 窓は文書の窓と同じ `ViewerWindowController` で、文書が入ると(最初の `switchFile`)
/// `ViewerWindowManager.register` がここから外して文書の台帳へ移す(TASK-944.2)。
/// 文書の台帳・セッション復元・利用履歴には載らない。
@MainActor
final class DocumentlessWindows {
    private(set) var controllers: [ViewerWindowController] = []
    /// 窓の生成(マネージャの `makeController`)。共有依存の渡し先をマネージャ 1 か所に保つ。
    private let makeController: (ViewerWindowOpening, CLIOpenOptions, SidebarInheritance.Seed) -> ViewerWindowController
    /// 開いている全ての窓(文書の窓と文書の無い窓)。フォルダー窓の再利用の候補。
    private let allControllers: () -> [ViewerWindowController]

    init(
        makeController: @escaping (ViewerWindowOpening, CLIOpenOptions, SidebarInheritance.Seed)
            -> ViewerWindowController,
        allControllers: @escaping () -> [ViewerWindowController]
    ) {
        self.makeController = makeController
        self.allControllers = allControllers
    }

    /// ⌘T。起点の窓がサイドバーを持てば、その位置・開閉・展開から始める。起点が無ければ
    /// ホームを起点に、畳んだサイドバーで始める(TASK-944 の決定)。
    @discardableResult
    func open(relativeTo sourceWindow: NSWindow?) -> ViewerWindowController {
        let source = Self.tabSource(sourceWindow)
        let directory = SidebarInheritance.currentDirectory(of: source)
        var seed = SidebarInheritance.seed(from: source, opensAsTab: true)
        if directory == nil { seed.sidebarCollapsed = true }
        let controller = makeController(.empty(sidebarAt: directory), CLIOpenOptions(), seed)
        present(controller, asTabOf: source, select: true)
        return controller
    }

    /// フォルダーの一覧を本文に出す窓を開く(`befold <ディレクトリ>`・Finder、サイドバーの
    /// フォルダー行の「新しいタブ/ウィンドウで開く」)。ファイルは開かない(ADR 0013 決定 5)。
    ///
    /// 同じフォルダーの一覧を出している窓があれば、文書の窓と同じ表
    /// (`ViewerWindowOpenPolicy.reusableWindow`)で再利用する。候補は文書のある窓も含む全ての窓で、
    /// 照合は本文の意図で行う(サイドバーのルートは見ない)。CLI の表示オプションは再利用した窓にも
    /// 当てる(黙って捨てない / TASK-413)。
    @discardableResult
    func openFolder(
        _ directory: URL, options: CLIOpenOptions, disposition: OpenDisposition, relativeTo sourceWindow: NSWindow?
    ) -> ViewerWindowController {
        NSApplication.shared.activate()
        let key = directory.normalizedPathKey
        let showing = allControllers().filter { $0.presentationIntent.target.folderURL?.normalizedPathKey == key }
        let folderWindow: ViewerWindowController
        if let existing = ViewerWindowOpenPolicy.reusableController(
            from: showing, disposition: disposition, relativeTo: sourceWindow
        ) {
            existing.window?.makeKeyAndOrderFront(nil)
            folderWindow = existing
        } else {
            let source = disposition == .newTab ? Self.tabSource(sourceWindow) : nil
            folderWindow = makeController(.folder(directory), options, .none)
            present(folderWindow, asTabOf: source, select: source == nil)
        }
        // ディレクトリを開いたのでサイドバーは既定で出す(`--no-sidebar` が優先)。
        ViewerDisplayOptionsApplier.apply(options, to: folderWindow, forceSidebarVisible: true)
        return folderWindow
    }

    /// 文書が入った窓・閉じた窓を外す。呼ぶのは `ViewerWindowManager` の `register` / `forget` だけ。
    func remove(_ controller: ViewerWindowController) {
        controllers.removeAll { $0 === controller }
    }

    /// タブを足せる起点。スライド窓などタブに合流しない窓なら nil(新しい窓になる)。
    private static func tabSource(_ window: NSWindow?) -> NSWindow? {
        window is ViewerDocumentWindow && window?.tabbingMode != .disallowed ? window : nil
    }

    private func present(_ controller: ViewerWindowController, asTabOf source: NSWindow?, select: Bool) {
        controllers.append(controller)
        ViewerTabGrouping.present(controller.window, asTabOf: source, placement: .end, select: select) {
            controller.showWindow(nil)
        }
    }
}
