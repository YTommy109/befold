import AppKit

/// ツールバー上の各アイテムへ現在の状態を反映する処理。
///
/// 型の外から呼んでよいのは `refreshToolbarState()` のみ。`apply*State(to:)` は
/// `ViewerToolbarController.layout` の applyState から呼ばれるため internal だが、
/// 個別に呼ばず必ず `refreshToolbarState()` を経由する。
extension ViewerToolbarController {
    /// 現在の状態を、ツールバー上の全アイテムへ一括で反映する。
    /// 状態を変える側(履歴移動・モード切替・行番号/ブックマークのトグル・
    /// 読み込み完了・CLI からの表示オプション上書き)はすべてここだけを呼ぶ。
    /// アイテムごとの反映規則は layout の applyState に集約されているため、
    /// 新しいアイテムや新しい状態が増えても呼び出し側は変わらない。
    func refreshToolbarState() {
        guard let items = window?.toolbar?.items else { return }
        for item in items {
            Self.layout.first { $0.identifier == item.itemIdentifier }?.spec?.applyState(self, item)
        }
    }

    /// 戻る/進むアイテム 1 つへ現在の履歴状態とツールチップを反映する。
    func applyHistoryState(to item: NSToolbarItem) {
        guard let button = item.view as? HistoryButtonView, let host else { return }
        let isBack = item.itemIdentifier == Self.backItemIdentifier
        let history = host.navigationHistory
        if isBack {
            button.updateState(isEnabled: history.canGoBack, entries: history.backEntries())
        } else {
            button.updateState(isEnabled: history.canGoForward, entries: history.forwardEntries())
        }
        item.toolTip = String(localized: isBack ? "toolbar.back" : "toolbar.forward", bundle: .l10n)
    }

    /// モード切替セグメントの選択状態・有効/無効を現在のファイル種別に合わせて反映する。
    /// プレビューできない種別(.code)ではソース側を、テキストソースを持たない
    /// バイナリ種別(画像・PDF)ではプレビュー側を、それぞれ選択済み・唯一の有効状態にする。
    /// 選択位置は側だけで決める(差分表示中も、いまの側のセグメントが選ばれたまま)。
    func applyModeToggleState(to item: NSToolbarItem) {
        guard let host, let segmentedControl = item.view as? NSSegmentedControl else { return }
        for (index, side) in ModeSegments.all.enumerated() {
            segmentedControl.setEnabled(host.canSelect(side), forSegment: index)
        }
        segmentedControl.selectedSegment = ModeSegments.index(for: host.effectiveDisplayMode)
    }

    /// 差分ボタンの有効/無効・オンオフ表示・ツールチップを反映する。
    func applyDiffState(to item: NSToolbarItem) {
        guard let host, let control = item.view as? NSSegmentedControl else { return }
        let isShown = host.effectiveDisplayMode.showsDiff
        let label = ViewerCommandTitles.diff(isShown: isShown)
        control.isEnabled = host.effectiveDisplayMode.togglingDiff(canSelect: host.canSelect) != nil
        control.setAccessibilityLabel(label)
        Self.setToggleSegment(control, symbol: Self.diffSymbol, isOn: isShown)
        item.toolTip = label
        item.menuFormRepresentation?.title = label
    }

    /// 差分レイアウトボタン。左右分割のときにオン(選択)にする。
    /// 設定はアプリ全体共有なので、⌘\\ やメニューからの変更は全窓の再同期で届く。
    func applyDiffLayoutState(to item: NSToolbarItem) {
        guard let host, let control = item.view as? NSSegmentedControl else { return }
        control.isEnabled = host.capabilities.canToggleDiffLayout
        Self.setToggleSegment(control, symbol: Self.diffLayoutSymbol, isOn: host.isDiffLayoutSideBySide)
    }

    /// オン・オフのセグメントへ状態を反映する。1 区画のセグメントは選択中のアイコンを白で描き、
    /// 地のグレーに埋もれる(macOS 27 で実測。モード切替の選択は黒のまま)。選択中だけ文字色で塗った
    /// 画像に差し替えて、モード切替の選択と見た目を揃える。
    static func setToggleSegment(_ control: NSSegmentedControl, symbol: String, isOn: Bool) {
        control.setSelected(isOn, forSegment: 0)
        let label = control.accessibilityLabel() ?? ""
        control.setImage(isOn ? selectedSymbolImage(symbol) : symbolImage(symbol, label: label), forSegment: 0)
    }

    /// 選択中のオン・オフセグメントのアイコン。文字色(外観に追従する動的色)で塗る。
    private static func selectedSymbolImage(_ symbol: String) -> NSImage {
        let key = symbol + "#selected"
        if let cached = symbolImages[key] { return cached }
        let image = symbolImage(symbol, label: "")
            .withSymbolConfiguration(.init(paletteColors: [.labelColor]))!
        symbolImages[key] = image
        return image
    }

    /// セグメントのアイコン。`refreshToolbarState` は再読込のたびに走るため、
    /// シンボル名ごとに 1 枚だけ作って使い回す。
    private static var symbolImages: [String: NSImage] = [:]

    /// シンボル名ごとに 1 枚だけ作って使い回すため、同じシンボルからは常に同一インスタンスが
    /// 返る。テストはこの同一性でアイテムへの反映を確かめる。
    /// 共有物なので説明は作成時の `label` のまま書き換えない(窓ごとに違う状態を載せると、
    /// 別の窓の状態が読み上げられる)。状態で変わる説明はボタン側へ付ける。
    static func symbolImage(_ symbol: String, label: String) -> NSImage {
        if let cached = symbolImages[symbol] { return cached }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)!
        symbolImages[symbol] = image
        return image
    }

    /// 行番号アイテムの有効/無効・オンオフ表示・ツールチップを現在の表示状態に合わせて反映する。
    func applyLineNumbersState(to item: NSToolbarItem) {
        guard let host, let control = item.view as? NSSegmentedControl else { return }
        let canToggle = host.capabilities.canToggleLineNumbers
        control.isEnabled = canToggle
        // 設定はレンダリング表示中も残るが、行番号を出せない間はオンに見せない(押せないのに選択中に見える)。
        Self.setToggleSegment(control, symbol: "list.number", isOn: canToggle && host.store.showLineNumbers)
        item.toolTip = ViewerCommandTitles.lineNumbers(isShown: host.store.showLineNumbers)
        control.setAccessibilityLabel(item.toolTip)
        item.menuFormRepresentation?.title = item.toolTip ?? item.label
    }

    /// ブックマークアイテムのアイコン(bookmark/bookmark.fill)・選択表示・ツールチップを
    /// 現在ファイルのブックマーク状態に合わせて反映する。
    func applyBookmarkState(to item: NSToolbarItem) {
        guard let host, let control = item.view as? NSSegmentedControl else { return }
        control.isEnabled = host.capabilities.canBookmark
        let isBookmarked = host.isBookmarked
        let label = ViewerCommandTitles.bookmark(isBookmarked: isBookmarked)
        control.setAccessibilityLabel(label)
        Self.setToggleSegment(control, symbol: isBookmarked ? "bookmark.fill" : "bookmark", isOn: isBookmarked)
        item.toolTip = label
    }
}
