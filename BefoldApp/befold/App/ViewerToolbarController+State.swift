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
        let label = String(localized: isBack ? "toolbar.back" : "toolbar.forward", bundle: .l10n)
        item.toolTip = (isBack ? ButtonCommand.back : .forward).tooltip(label)
    }

    /// モード切替セグメントの選択状態・有効/無効を現在のファイル種別に合わせて反映する。
    /// プレビューできない種別(.code)ではソース側を、テキストソースを持たない
    /// バイナリ種別(画像・PDF)ではプレビュー側を、それぞれ選択済み・唯一の有効状態にする。
    /// 選択位置は側だけで決める(差分表示中も、いまの側のセグメントが選ばれたまま)。
    func applyModeToggleState(to item: NSToolbarItem) {
        guard let host, let segmentedControl = item.view as? NSSegmentedControl else { return }
        for (index, side) in ModeSegments.all.enumerated() {
            segmentedControl.setEnabled(host.canSelect(side), forSegment: index)
            let label = String(localized: ModeSegments.labelKey(for: side), bundle: .l10n)
            let command: ButtonCommand = side.isSourceMode ? .source : .rendered
            segmentedControl.setToolTip(command.tooltip(label), forSegment: index)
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
        ToolbarSegmentControls.setToggleSegment(control, symbol: Self.diffSymbol, isOn: isShown)
        item.toolTip = ButtonCommand.diff.tooltip(label)
        item.menuFormRepresentation?.title = label
    }

    /// 差分レイアウトボタン。左右分割のときにオン(選択)にする。
    /// 設定はアプリ全体共有なので、⌘\\ やメニューからの変更は全窓の再同期で届く。
    func applyDiffLayoutState(to item: NSToolbarItem) {
        guard let host, let control = item.view as? NSSegmentedControl else { return }
        control.isEnabled = host.capabilities.canToggleDiffLayout
        ToolbarSegmentControls.setToggleSegment(
            control,
            symbol: Self.diffLayoutSymbol,
            isOn: host.isDiffLayoutSideBySide
        )
        item.toolTip = ButtonCommand.diffLayout.tooltip(item.label)
    }

    /// 行番号アイテムの有効/無効・オンオフ表示・ツールチップを現在の表示状態に合わせて反映する。
    func applyLineNumbersState(to item: NSToolbarItem) {
        guard let host, let control = item.view as? NSSegmentedControl else { return }
        let canToggle = host.capabilities.canToggleLineNumbers
        control.isEnabled = canToggle
        // 設定はレンダリング表示中も残るが、行番号を出せない間はオンに見せない(押せないのに選択中に見える)。
        ToolbarSegmentControls.setToggleSegment(
            control,
            symbol: "list.number",
            isOn: canToggle && host.store.showLineNumbers
        )
        let label = ViewerCommandTitles.lineNumbers(isShown: host.store.showLineNumbers)
        item.toolTip = ButtonCommand.lineNumbers.tooltip(label)
        control.setAccessibilityLabel(label)
        item.menuFormRepresentation?.title = label
    }

    /// ブックマークアイテムのアイコン(bookmark/bookmark.fill)・選択表示・ツールチップを
    /// 現在ファイルのブックマーク状態に合わせて反映する。
    func applyBookmarkState(to item: NSToolbarItem) {
        guard let host, let control = item.view as? NSSegmentedControl else { return }
        control.isEnabled = host.capabilities.canBookmark
        let isBookmarked = host.isBookmarked
        let label = ViewerCommandTitles.bookmark(isBookmarked: isBookmarked)
        control.setAccessibilityLabel(label)
        ToolbarSegmentControls.setToggleSegment(
            control,
            symbol: isBookmarked ? "bookmark.fill" : "bookmark",
            isOn: isBookmarked
        )
        item.toolTip = ButtonCommand.bookmark.tooltip(label)
    }
}
