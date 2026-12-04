import AppKit

/// ツールバーのボタン・セグメント・オーバーフローメニュー項目から呼ばれるアクション。
/// いずれも host への委譲のみを行う。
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
        host.selectSide(toSource: ModeSegments.all[index].isSourceMode)
    }

    /// 差分ボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func diffItemClicked(_ sender: Any?) {
        host?.toggleDiff(sender)
    }

    /// 差分レイアウトボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func diffLayoutItemClicked(_ sender: Any?) {
        host?.toggleDiffLayout(sender)
    }

    /// 行番号ボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func lineNumbersItemClicked(_ sender: Any?) {
        host?.toggleLineNumbers(sender)
    }

    /// ブックマークボタン・メニュー表現の共通アクション。host へトグルを委譲する。
    @objc func bookmarkItemClicked(_ sender: Any?) {
        host?.toggleBookmark(sender)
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
