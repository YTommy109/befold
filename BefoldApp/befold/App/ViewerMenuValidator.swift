import AppKit

// MARK: - Menu Validation

/// メニュー有効判定が参照するウィンドウ側の状態。ウィンドウそのものではなく
/// 「判定に要る値」だけを露出させ、`ViewerMenuValidator` をウィンドウ生成なしに検証できるようにする。
@MainActor
protocol ViewerMenuValidationSource: AnyObject {
    /// いま何ができるか(ADR 0002 段 2)。有効/無効の条件はすべてこの値が持つ。
    var capabilities: ViewerCapabilities { get }
    /// ソース表示中か。⌘U の項目名(「ソースを表示」/「レンダリングを表示」)に使う。
    var isSourceMode: Bool { get }
    /// 行番号を表示中か。項目名の切り替えに使う。
    var showLineNumbers: Bool { get }
    /// 現在ファイルがブックマーク済みか。項目名の切り替えに使う。
    var isBookmarked: Bool { get }
    /// ファイル履歴を戻れるか。
    var canGoBack: Bool { get }
    /// ファイル履歴を進めるか。
    var canGoForward: Bool { get }
    /// チェックを付ける側(⌘1 / ⌘2)と差分の題名(⌘3)を決めるモード。
    var effectiveDisplayMode: ViewerDisplayMode { get }
    /// 差分レイアウトが左右分割か(⌘\\ のチェック状態)。
    var isDiffLayoutSideBySide: Bool { get }
    /// サイドバーが畳まれているか。⌘←(サイドバーへフォーカス)の有効判定に使う。
    var isSidebarCollapsed: Bool { get }
    /// サイドバーを開ける窓か。⌘S(サイドバーの表示切替)の有効判定に使う(TASK-593.2)。
    var allowsSidebar: Bool { get }
    /// 比較基準項目の現在値・選択肢・有効可否(TASK-679)。
    var comparisonMenuState: ComparisonMenuState { get }
}

/// メインメニュー・ツールバー項目の有効判定と表示名を決める対応表。
///
/// ここが持つのは「どのセレクタがどの能力・どの項目名に対応するか」だけで、
/// **有効/無効の条件そのものは書かない**(条件は `ViewerCapabilities` の 1 箇所 / ADR 0002)。
///
/// `@objc` アクションの実体は NSResponder チェーンを辿って届く必要があるため
/// `ViewerWindowController+MenuActions.swift` に残る。ここへ移したのは判定側だけで、
/// セレクタはその実体を指す。
@MainActor
enum ViewerMenuValidator {
    /// `NSMenuItemValidation` の実装本体。担当外の項目は既定どおり有効(true)を返す。
    /// 項目名・チェック状態の更新も、判定と同じ場所で行う(片方だけ古い表示になるのを防ぐ)。
    static func validate(_ menuItem: NSMenuItem, source: some ViewerMenuValidationSource) -> Bool {
        let capabilities = source.capabilities
        if menuItem.action == #selector(ViewerWindowController.toggleSourceView(_:)) {
            menuItem.title = ViewerCommandTitles.sourceView(isSourceMode: source.isSourceMode)
            return capabilities.canToggleSourceMode
        }
        if menuItem.action == #selector(ViewerWindowController.toggleLineNumbers(_:)) {
            menuItem.title = ViewerCommandTitles.lineNumbers(isShown: source.showLineNumbers)
            return capabilities.canToggleLineNumbers
        }
        if let enabled = validateDisplayModeItem(menuItem, source: source) {
            return enabled
        }
        if menuItem.action == #selector(ViewerWindowController.toggleBookmark(_:)) {
            menuItem.title = ViewerCommandTitles.bookmark(isBookmarked: source.isBookmarked)
            return capabilities.canBookmark
        }
        if let enabled = validateFocusTraversalItem(menuItem, source: source) {
            return enabled
        }
        if menuItem.action == #selector(ViewerWindowController.goBack(_:)) {
            return source.canGoBack
        }
        if menuItem.action == #selector(ViewerWindowController.goForward(_:)) {
            return source.canGoForward
        }
        if menuItem.action == #selector(ViewerWindowController.find(_:)) {
            return capabilities.canFind
        }
        if let enabled = validateDocumentJumpItem(menuItem, capabilities: capabilities) {
            return enabled
        }
        if let enabled = validateDocumentCommandItem(menuItem, capabilities: capabilities) {
            return enabled
        }
        return true
    }

    /// 表示の側の選択(⌘1 / ⌘2)・差分のオン・オフ(⌘3)・レイアウト切替(⌘\\)の validate。
    /// 自分の担当外の項目には nil を返し、呼び出し側(validate)の判定を続けさせる。
    /// サイドバーと本文の行き来（⌘← / ⌘→ / TASK-584）。担当外なら nil。
    ///
    /// **⌘← は畳んでいるときだけ無効。** 行が 1 つも描かれていないサイドバーへ
    /// フォーカスを送っても、キー操作の宛先が消えるだけになる。
    /// かつてサイドバーの「上位フォルダーへ移動」と重なっていたが、そちらを廃止したので
    /// 文脈で意味を分ける必要は無くなった（上へ出る手段は ⌘↑ と delete）。
    ///
    /// **⌘→ は常に有効。** どの種別でも「本文を読む」ことはできるので、能力では絞らない。
    private static func validateFocusTraversalItem(
        _ menuItem: NSMenuItem, source: some ViewerMenuValidationSource
    ) -> Bool? {
        // ⌘S。スライド窓では開けないので選ばせない。**実際に開かせない担保は
        // `ViewerSplitViewController.toggleSidebar(_:)` 側**で、ここは表示の手当て。
        if menuItem.action == #selector(NSSplitViewController.toggleSidebar(_:)) {
            return source.allowsSidebar
        }
        // ⌘←。スライド窓は常に畳まれているので、この既存の規則でそのまま無効になる
        // (種別の分岐を足さない)。
        if menuItem.action == #selector(ViewerWindowController.focusSidebar(_:)) {
            return !source.isSidebarCollapsed
        }
        if menuItem.action == #selector(ViewerWindowController.focusContentSurface(_:)) {
            return true
        }
        return nil
    }

    private static func validateDisplayModeItem(
        _ menuItem: NSMenuItem, source: some ViewerMenuValidationSource
    ) -> Bool? {
        // ⌘1 / ⌘2 のチェックは側で判定する(差分表示中もいまの側に付く)。
        if menuItem.action == #selector(ViewerWindowController.selectDisplayMode(_:)) {
            guard let side = ModeSegments.side(menuItemTag: menuItem.tag) else { return false }
            menuItem.state = source.effectiveDisplayMode.isSourceMode == side.isSourceMode ? .on : .off
            return source.capabilities.canSelect(side)
        }
        // ⌘3 は行番号と同じく題名でオンオフを示す。有効可否は行き先があるか(差分表示中は
        // 素の表示へ戻れるので、git が使えなくなっても切れる)。
        if menuItem.action == #selector(ViewerWindowController.toggleDiff(_:)) {
            let mode = source.effectiveDisplayMode
            menuItem.title = ViewerCommandTitles.diff(isShown: mode.showsDiff)
            return mode.togglingDiff(canSelect: source.capabilities.canSelect) != nil
        }
        if menuItem.action == #selector(ViewerWindowController.toggleDiffLayout(_:)) {
            menuItem.state = source.isDiffLayoutSideBySide ? .on : .off
            return source.capabilities.canToggleDiffLayout
        }
        if menuItem.action == #selector(ViewerWindowController.selectComparisonTarget(_:)) {
            let state = source.comparisonMenuState
            let target = ComparisonTargetPresentation.target(menuItemTag: menuItem.tag)
            // スタック全体は選択肢に無いときは項目ごと隠す(サイドバーの▾と同じ規則)。
            menuItem.isHidden = target.map { !state.selectable.contains($0) } ?? true
            menuItem.state = target == state.current ? .on : .off
            return target != nil && state.isAvailable
        }
        return nil
    }

    /// Edit > ジャンプ… と 次を検索 / 前を検索 の validate。ジャンプは使える種類が無ければ
    /// 検索へ倒れ(TASK-485.28)、次・前は開いているバー(検索かジャンプ)の前後移動なので
    /// (TASK-485.34)、どちらもジャンプか検索のどちらかができれば有効。実行経路
    /// (`DocumentCommandController`)と同じ `canToggleJump` を読む(TASK-485.32)。
    /// 自分の担当外の項目には nil を返す(`validateDisplayModeItem` と同じ形)。
    private static func validateDocumentJumpItem(
        _ menuItem: NSMenuItem, capabilities: ViewerCapabilities
    ) -> Bool? {
        guard let action = menuItem.action, barActions.contains(action) else { return nil }
        return capabilities.canToggleJump
    }

    /// 文書に対する操作(印刷・ズーム)の validate。どれも「その能力があるか」を
    /// 引くだけなので 1 つにまとめる。担当外の項目には nil を返す
    /// (`validateDisplayModeItem` と同じ形)。
    private static func validateDocumentCommandItem(
        _ menuItem: NSMenuItem, capabilities: ViewerCapabilities
    ) -> Bool? {
        guard let action = menuItem.action else { return nil }
        if action == #selector(ViewerWindowController.printDocument(_:)) { return capabilities.canPrint }
        if zoomActions.contains(action) { return capabilities.canZoom }
        return nil
    }

    /// 検索とジャンプのどちらかのバーに効く項目(⇧⌘F / ⌘G / ⇧⌘G)。どれも同じ能力を見る。
    /// ⌘G / ⇧⌘G は開いているバー(検索かジャンプ)の前後移動なので(TASK-485.34)、
    /// ⌘F と同じ `canFind` を見ると、ジャンプ可・検索不可の表示でジャンプバーを
    /// 開いているのに項目がグレーになる。
    private static let barActions: [Selector] = [
        #selector(ViewerWindowController.documentJump(_:)),
        #selector(ViewerWindowController.findNext(_:)),
        #selector(ViewerWindowController.findPrevious(_:)),
    ]

    /// ズーム系(拡大・縮小・等倍)。どれも同じ能力を見る。
    private static let zoomActions: [Selector] = [
        #selector(ViewerWindowController.zoomIn(_:)),
        #selector(ViewerWindowController.zoomOut(_:)),
        #selector(ViewerWindowController.resetZoom(_:)),
    ]
}

// MARK: - ViewerMenuValidationSource

/// 判定に要る値のうち、他の名前で持っているものだけをここで橋渡しする
/// (残り——capabilities / isSourceMode / isBookmarked / effectiveDisplayMode /
/// isDiffLayoutSideBySide——は既存の同名メンバーがそのまま要求を満たす)。
extension ViewerWindowController: ViewerMenuValidationSource {
    var showLineNumbers: Bool {
        store.showLineNumbers
    }

    var canGoBack: Bool {
        navigationHistory.canGoBack
    }

    var canGoForward: Bool {
        navigationHistory.canGoForward
    }

    /// 分割ビューが未配線（テストの最小構成など）なら「畳んでいない」として扱う。
    /// 有効側へ倒すのは、判定できないことを理由に操作を塞がないため。
    var isSidebarCollapsed: Bool {
        sidebarCollapsible?.isSidebarCollapsed ?? false
    }

    /// 種別が決める(TASK-593.2)。**分割ビューの配線に依存させない**——未配線を
    /// 「開ける」に倒すと、スライド窓の生成途中の一瞬だけ ⌘S が有効になる形ができる。
    var allowsSidebar: Bool {
        kind.allowsSidebar
    }

    var comparisonMenuState: ComparisonMenuState {
        ComparisonMenuState(
            current: comparisonTarget,
            selectable: ComparisonTargetPresentation.selectableTargets(
                current: comparisonTarget,
                resolution: fileListModel.gitStatus?.comparison
            ),
            isAvailable: kind.allowsSidebar && fileListModel.pathBase.canFilterChangedFiles
        )
    }
}
