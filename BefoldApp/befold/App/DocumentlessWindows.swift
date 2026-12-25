import AppKit
import BefoldKit

/// 文書を持たない窓(⌘T の空タブ・⌘N の窓・フォルダーの一覧を本文に出す窓)を開く口。
/// 窓は文書の窓と同じ `ViewerWindowController` で、台帳も文書の窓と同じ
/// `ViewerWindowManager.controllers` に載る(文書が入っても載せ替えない / TASK-947.1)。
/// 文書を開くまではセッション復元・利用履歴には載らない。
@MainActor
final class DocumentlessWindows {
    /// 窓の生成(マネージャの `makeController`)。共有依存の渡し先をマネージャ 1 か所に保つ。
    private let makeController: (ViewerWindowOpening, CLIOpenOptions, SidebarInheritance.Seed) -> ViewerWindowController
    /// 台帳への登録(マネージャの `register`)。台帳の書き換え口をマネージャ 1 か所に保つ。
    private let register: (ViewerWindowController) -> Void
    /// 開いている全ての窓(文書の窓と文書の無い窓)。フォルダー窓の再利用の候補。
    private let allControllers: () -> [ViewerWindowController]

    init(
        makeController: @escaping (ViewerWindowOpening, CLIOpenOptions, SidebarInheritance.Seed)
            -> ViewerWindowController,
        register: @escaping (ViewerWindowController) -> Void,
        allControllers: @escaping () -> [ViewerWindowController]
    ) {
        self.makeController = makeController
        self.register = register
        self.allControllers = allControllers
    }

    /// ⌘T。起点の窓がサイドバーを持てば、その位置・開閉・展開から始める。起点が無ければ
    /// ホームを起点に、畳んだサイドバーで始める(TASK-944 の決定)。
    @discardableResult
    func open(relativeTo sourceWindow: NSWindow?) -> ViewerWindowController {
        let source = Self.tabSource(sourceWindow)
        let controller = makeEmpty(inheritingFrom: source, opensAsTab: true) { .empty(sidebarAt: $0) }
        present(controller, asTabOf: source, select: true)
        return controller
    }

    /// ⌘N。手前の窓のタブには入れず、独立した窓で開く(TASK-963)。サイドバーの位置・一覧・展開は
    /// ⌘T と同じく起点から引き継ぎ、開閉は「新しいウィンドウで開く」と同じく保存値から始める。
    /// 起点が無ければ ⌘T と同じ。
    @discardableResult
    func openWindow(relativeTo sourceWindow: NSWindow?) -> ViewerWindowController {
        let source = Self.tabSource(sourceWindow)
        let controller = makeEmpty(inheritingFrom: source, opensAsTab: false) { .emptyWindow(sidebarAt: $0) }
        ViewerTabGrouping.withoutAutomaticTabbing {
            present(controller, asTabOf: nil, select: true)
        }
        return controller
    }

    /// 文書もフォルダー一覧も出さない窓を作る。引き継ぐ位置が無ければ、サイドバーを畳んで始める。
    private func makeEmpty(
        inheritingFrom source: NSWindow?, opensAsTab: Bool, opening: (URL?) -> ViewerWindowOpening
    ) -> ViewerWindowController {
        let directory = SidebarInheritance.currentDirectory(of: source)
        var seed = SidebarInheritance.seed(from: source, opensAsTab: opensAsTab)
        if directory == nil { seed.sidebarCollapsed = true }
        return makeController(opening(directory), CLIOpenOptions(), seed)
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
        if let existing = ViewerWindowOpenPolicy.reusableController(
            from: showing, disposition: disposition, relativeTo: sourceWindow
        ) {
            existing.window?.makeKeyAndOrderFront(nil)
            // ディレクトリを開いたのでサイドバーは既定で出す(`--no-sidebar` が優先)。
            ViewerDisplayOptionsApplier.apply(options, to: existing, forceSidebarVisible: true)
            return existing
        }
        // 新しい窓は生成時に上書きを受け取る。ここで applier を呼ぶと 2 回当たる(TASK-945.3)。
        let source = disposition == .newTab ? Self.tabSource(sourceWindow) : nil
        let folderWindow = makeController(.folder(directory), options, .none)
        present(folderWindow, asTabOf: source, select: source == nil)
        return folderWindow
    }

    /// タブを足せる起点。スライド窓などタブに合流しない窓なら nil(新しい窓になる)。
    private static func tabSource(_ window: NSWindow?) -> NSWindow? {
        window is ViewerDocumentWindow && window?.tabbingMode != .disallowed ? window : nil
    }

    private func present(_ controller: ViewerWindowController, asTabOf source: NSWindow?, select: Bool) {
        register(controller)
        ViewerTabGrouping.present(controller.window, asTabOf: source, placement: .end, select: select) {
            controller.showWindow(nil)
        }
    }
}
