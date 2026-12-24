import AppKit
import BefoldKit

/// 窓を開くときの**純粋な判定**。副作用を持たず、`ViewerWindowManager` の状態も引かない
/// (候補や記憶は引数で受ける)。openViewer の経路から規則だけを切り出したもの。
enum ViewerWindowOpenPolicy {
    /// 起点の窓を踏まえて解釈し直した disposition(TASK-615)。
    ///
    /// 起点を名指しした `.currentTab`(文書の無い窓を起点にした要求。`documentlessHost` を参照)で、
    /// 起点に先の要求が既に文書を入れていたら、`.newTab` として扱う。起点の文書を上書きしない
    /// (TASK-944.2)。
    ///
    /// 起点がタブへ合流しない種別(`joinsTabs == false`)なら、`.newTab` は成立しないので
    /// `.newWindow` として扱う。スライド窓の `tabbingMode = .disallowed` が止めるのは
    /// **自動**タブ化だけで、`NSWindow.addTabbedWindow(_:ordered:)` による明示的な結合は
    /// 通る(実測: `tabbingMode.rawValue == 2` のまま `tabGroup` が非 nil になった)。
    /// 器の側で防げないため、開く経路で倒す。
    ///
    /// **起点の種別で分岐するのはこの型だけ。** 呼び出し側(`openViewer`)は戻り値を同名の
    /// ローカルで shadow し、以降の再利用判定・タブ結合・選択がすべて解釈後の値を見る形にする。
    @MainActor
    static func effectiveDisposition(
        _ disposition: OpenDisposition, relativeTo sourceWindow: NSWindow?
    ) -> OpenDisposition {
        if disposition == .currentTab, ActiveViewerProvider.viewer(of: sourceWindow)?.fileURL != nil { return .newTab }
        guard disposition == .newTab,
              let controller = sourceWindow?.windowController as? ViewerWindowController,
              !controller.kind.joinsTabs
        else { return disposition }
        return .newWindow
    }

    /// この要求をその場で受ける文書の無い窓(TASK-944.2)。起点を名指しした `.currentTab` は、
    /// 文書の無い窓を起点にした要求(UI から開く・ドロップ・開くパネル)だけが送る。その窓に
    /// まだ文書が無ければ、窓の中で切り替えて文書を開く(文書の窓のサイドバー選択と同じ)。
    @MainActor
    static func documentlessHost(
        _ disposition: OpenDisposition, relativeTo sourceWindow: NSWindow?
    ) -> ViewerWindowController? {
        guard disposition == .currentTab else { return nil }
        return ActiveViewerProvider.viewer(of: sourceWindow).flatMap { $0.fileURL == nil ? $0 : nil }
    }

    /// 開くパネルと Quick Open の起点のフォルダー(TASK-944.3)。文書の親、文書が無ければサイドバーの
    /// 表示中フォルダー。窓が無ければ nil(呼び出し側がホームなどへ倒す)。
    @MainActor
    static func originDirectory(of controller: ViewerWindowController?) -> URL? {
        controller.map { $0.fileURL?.deletingLastPathComponent() ?? $0.fileListModel.currentDirectory }
    }

    /// 文書の無い窓ならその窓(UI から開く要求の起点にする)。文書の窓なら nil。
    @MainActor
    static func documentlessWindow(of controller: ViewerWindowController?) -> NSWindow? {
        controller.flatMap { $0.fileURL == nil ? $0.window : nil }
    }

    /// 記憶済みのリスト(Open Recent・ブックマーク)から開くとき、既存の窓を探す範囲。起点と要求の
    /// 組で表し、`reusableWindow` の同じ表で引く。見つかれば、その組のまま開いて前面に出す。
    ///
    /// 文書が入る前の ⌘N の窓(TASK-963)では同じタブグループだけを探す。別の窓で開いているファイルは、利用者が
    /// 新しい窓を選んだのでその中で開く。ほかはどの窓で開いていてもよい(TASK-916)。
    ///
    /// **要求の時点で決める。** 続けて選んだ 2 回目は、解決を待つ間に窓へ文書が入っている。
    @MainActor
    static func existingWindowScope(from sourceWindow: NSWindow?) -> OpenRequest {
        guard isDocumentless(sourceWindow),
              ActiveViewerProvider.viewer(of: sourceWindow)?.openedAsNewWindow == true
        else { return OpenRequest(disposition: .currentTab, sourceWindow: nil) }
        return OpenRequest(disposition: .newTab, sourceWindow: sourceWindow)
    }

    /// 起点がまだ文書を持たない窓か。文書の無い窓を起点にした要求を、選んだ順に並べる判定と、
    /// 複数の文書を順にタブへ開くときの最初の 1 件の扱い(`tabBatchDisposition`)が共有する。
    @MainActor
    static func isDocumentless(_ window: NSWindow?) -> Bool {
        documentlessWindow(of: ActiveViewerProvider.viewer(of: window)) != nil
    }

    /// 複数の文書を順にタブへ開くときの要求。起点に文書が無ければ最初の 1 件をその窓で開き、
    /// 以降は新しいタブ。
    @MainActor
    static func tabBatchDisposition(relativeTo sourceWindow: NSWindow) -> OpenDisposition {
        isDocumentless(sourceWindow) ? .currentTab : .newTab
    }

    /// 要求と、その起点の組。
    struct OpenRequest {
        let disposition: OpenDisposition
        let sourceWindow: NSWindow?
    }

    /// 起点の窓が要求の後に閉じたときの行き先(TASK-917)。**開く経路はすべて
    /// `ViewerWindowManager.openViewer` の入口でここを通る**ので、経路ごとに閉じた起点を判定しない。
    /// 起点が閉じていれば起点なしで開く。要求は捨てず、閉じた窓のタブも作らない。新しい窓・
    /// スライドの要求はその種類のまま開く。
    ///
    /// 判定するのは befold の窓(`ViewerDocumentWindow`)だけ。それ以外の窓はそのまま通す。
    @MainActor
    static func resolveOrigin(
        _ disposition: OpenDisposition, relativeTo sourceWindow: NSWindow?, isOpen: (NSWindow) -> Bool
    ) -> OpenRequest {
        guard let window = sourceWindow as? ViewerDocumentWindow, !isOpen(window) else {
            return OpenRequest(disposition: disposition, sourceWindow: sourceWindow)
        }
        // 起点に依存するのは現在のタブと新しいタブだけ。新しい窓・スライドの要求はそのまま開く。
        return OpenRequest(disposition: disposition == .newTab ? .currentTab : disposition, sourceWindow: nil)
    }

    /// 同じファイルを表示中の候補から、再利用できるコントローラを選ぶ(nil なら新規に開く)。
    ///
    /// 判定は 2 段で、**種別の絞り込みが先**。候補に残るのは `acceptsReopen` な種別だけで、
    /// これは disposition に関係なく全経路へ掛かる(TASK-613)。スライド窓は「再利用の規則が
    /// どれかと同じ」ではなく、**そもそも候補にならない**——`.currentTab` でも
    /// `.newTab` の重複抑止でも選ばれない。スライド窓でしか開いていないファイルを
    /// Finder / Quick Open から開くと、スライド窓が前面化して通常窓が開かず、
    /// 利用履歴にも載らなかった。
    ///
    /// 絞り込んだ候補に対して、disposition ごとの規則(`reusableWindow`)が続く。
    @MainActor
    static func reusableController(
        from candidates: [ViewerWindowController],
        disposition: OpenDisposition,
        relativeTo sourceWindow: NSWindow?
    ) -> ViewerWindowController? {
        reusableWindow(
            from: candidates.filter(\.kind.acceptsReopen),
            disposition: disposition,
            relativeTo: sourceWindow
        )
    }

    /// 同じ対象を出している候補から、disposition ごとの規則で再利用する窓を選ぶ(nil なら新規)。
    /// 文書の窓とフォルダーの一覧の窓(`DocumentlessWindows.openFolder`)が同じ表を通る。
    ///
    /// - `.currentTab`: Finder/CLI/リンクからの再オープン。どのウィンドウで開いていても
    ///   既存を前面化する(ウィンドウ内のサイドバー切替だけは openViewer を通らず
    ///   自ウィンドウを切り替える)。
    /// - `.newTab`: cmd+クリック等。起点ウィンドウと同じタブグループに同じファイルの
    ///   タブが既にあればそれを選択し、重複タブを作らない(TASK-487)。別ウィンドウで
    ///   開いているだけなら素通しし、起点のタブグループへ新しいタブを開く。
    /// - `.newWindow` / `.slide`: ユーザーが明示的に新しい窓を求めた経路なので常に素通しする
    ///   (既に開いているファイルで「新しいウィンドウで開く」が無反応に見える問題: issue #431)。
    @MainActor
    static func reusableWindow<Controller: NSWindowController>(
        from candidates: [Controller], disposition: OpenDisposition, relativeTo sourceWindow: NSWindow?
    ) -> Controller? {
        switch disposition {
        case .currentTab:
            return candidates.first
        case .newTab:
            guard let sourceWindow else { return nil }
            let siblings = ViewerTabGrouping.tabWindows(of: sourceWindow)
            return candidates.first { controller in
                guard let window = controller.window else { return false }
                return siblings.contains(window)
            }
        case .newWindow, .slide:
            return nil
        }
    }

    /// 新規ウィンドウのサイドバー初期開閉状態。
    ///
    /// 解決順: 種別 > CLI の明示指定(`--sidebar`/`--no-sidebar`) > フォルダーオープンに
    /// よる強制表示 > 起点の窓の現在値(タブだけ) > 利用者が最後に操作した値。
    ///
    /// `sourceCollapsed` を必須にしてあるのは、起点を持つ経路が渡し忘れると、同じタブグループで
    /// タブを切り替えるたびにサイドバーが開閉して見えるため(ADR 0002「窓の状態」)。
    ///
    /// **サイドバーを持たない種別は記憶を読まない**(TASK-593.2)。畳んでいることは種別の
    /// 帰結であって利用者の選択ではない(ADR 0002「窓の状態」)。`remembered` を
    /// `@autoclosure` で受けているのがその短絡の担保。
    static func initialSidebarCollapsed(
        kind: ViewerWindowKind,
        showSidebar: Bool?,
        forceSidebarVisible: Bool,
        sourceCollapsed: Bool?,
        remembered: @autoclosure () -> Bool
    ) -> Bool {
        guard kind.allowsSidebar else { return true }
        return requestedSidebarCollapsed(showSidebar: showSidebar, forceSidebarVisible: forceSidebarVisible)
            ?? sourceCollapsed ?? remembered()
    }

    /// 開く要求が指定するサイドバーの開閉。CLI の明示指定 > フォルダーオープンの強制表示。
    /// どちらも無ければ nil(新しい窓は起点・保存値へ進み、既存の窓は今のまま)。
    /// 新しい窓(`initialSidebarCollapsed`)と既存の窓(`ViewerDisplayOptionsApplier`)が共有する。
    static func requestedSidebarCollapsed(showSidebar: Bool?, forceSidebarVisible: Bool) -> Bool? {
        if let showSidebar { return !showSidebar }
        return forceSidebarVisible ? false : nil
    }
}
