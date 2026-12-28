import AppKit

/// ツールバーのボタン・セグメント・オーバーフローメニュー項目から呼ばれるアクション。
/// ボタンから来たときはショートカットを表示し、あとは host へ委譲する。
///
/// #selector で参照するため @objc かつ internal だが、呼び出し元は
/// `ViewerToolbarController.layout` の menuAction と生成したビューの action だけ。
/// 型の外から直接呼ばない。
extension ViewerToolbarController {
    /// モード切替セグメントコントロールの選択変更を受けて呼ばれる。
    /// 選ぶのは表示の側だけで、差分の有無は host が保つ(TASK-934)。
    @objc func modeSegmentChanged(_ sender: NSSegmentedControl) {
        let index = sender.selectedSegment
        guard ModeSegments.all.indices.contains(index), let host else { return }
        let side = ModeSegments.all[index]
        host.showShortcutHint(ModeSegments.command(for: side), from: sender)
        host.selectSide(toSource: side.isSourceMode)
    }

    /// 差分ボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func diffItemClicked(_ sender: Any?) {
        host?.showShortcutHint(.diff, from: sender)
        host?.toggleDiff(sender)
    }

    /// 差分レイアウトボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func diffLayoutItemClicked(_ sender: Any?) {
        host?.showShortcutHint(.diffLayout, from: sender)
        host?.toggleDiffLayout(sender)
    }

    /// 行番号ボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func lineNumbersItemClicked(_ sender: Any?) {
        host?.showShortcutHint(.lineNumbers, from: sender)
        host?.toggleLineNumbers(sender)
    }

    /// ブックマークボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func bookmarkItemClicked(_ sender: Any?) {
        host?.showShortcutHint(.bookmark, from: sender)
        host?.toggleBookmark(sender)
    }

    /// 戻る / 進むのボタンのクリック。履歴メニューの項目からは呼ばれない。
    func historyButtonClicked(by offset: Int) {
        host?.showShortcutHint(offset < 0 ? .back : .forward, from: nil)
        host?.navigateHistory(by: offset)
    }

    /// 戻るアイテムのメニュー表現から呼ばれる。
    @objc func goBackFromMenu(_ sender: Any?) {
        host?.navigateHistory(by: -1)
    }

    /// 進むアイテムのメニュー表現から呼ばれる。
    @objc func goForwardFromMenu(_ sender: Any?) {
        host?.navigateHistory(by: 1)
    }
}
