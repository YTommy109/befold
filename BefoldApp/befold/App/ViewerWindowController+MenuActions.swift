import AppKit
import BefoldKit

// MARK: - Menu / Toolbar Actions and Validation

/// メインメニュー・ツールバーから来るコマンドの受け口と、その有効判定。
///
/// **@objc アクションはコントローラ自身に生えている必要がある**(NSResponder チェーンを
/// 辿って届くため)。別クラスへは移せないので、実処理はそれぞれの担当
/// (`DocumentCommandController` / `ViewerDocumentPresenter` / `ViewerDiffPresenter`)へ委譲し、
/// ここには「どのコマンドがどこへ行くか」だけを置く。
///
/// その場で組み立てるコンテキストメニューのアクションはここではなく、メニューを作る側
/// (`ViewerWindowController+References.swift`)に置く。
///
/// 有効判定(`validateMenuItem`)の対応表は `ViewerMenuValidator` にあり、ここは受け口だけ。
@MainActor
extension ViewerWindowController {
    /// View > Zoom In。HTML 直接ロード時は WKWebView の pageZoom を、それ以外は JS ズーム実装を使う。
    @objc func zoomIn(_ sender: Any?) {
        documentCommands.zoomIn()
    }

    /// View > Zoom Out。
    @objc func zoomOut(_ sender: Any?) {
        documentCommands.zoomOut()
    }

    /// View > 既定のサイズ(⌘0)。倍率をその面の基準へ戻す(WebView は 100%、
    /// PDF はページ全体が収まる倍率。どちらも `ZoomStore.defaultZoom`)。
    @objc func resetZoom(_ sender: Any?) {
        documentCommands.resetZoom()
    }

    /// File > Print…。WebView の描画内容を印刷する。
    @objc func printDocument(_ sender: Any?) {
        documentCommands.printDocument(over: window)
    }

    /// Edit > 検索…(⌘F)。表示に依らず検索をトグルする(TASK-485.28)。
    /// HTML ファイルの直接ロード表示中は viewer.html の JS が存在しないため無効化する
    /// (validateMenuItem 側で判定)。
    @objc func find(_ sender: Any?) {
        documentCommands.toggleFind()
    }

    /// Edit > 次を検索。検索バーが開いている間のみ JS 側で処理される。
    @objc func findNext(_ sender: Any?) {
        documentCommands.findNext()
    }

    /// Edit > 前を検索。検索バーが開いている間のみ JS 側で処理される。
    @objc func findPrevious(_ sender: Any?) {
        documentCommands.findPrevious()
    }

    /// Edit > ジャンプ…(⇧⌘F)。使える種類のジャンプを、無ければ検索をトグルする(TASK-485.28)。
    @objc func documentJump(_ sender: Any?) {
        documentCommands.toggleJump()
    }

    /// View > Toggle Line Numbers / ツールバーの行番号ボタン。行番号表示の有無を切り替える。
    @objc func toggleLineNumbers(_ sender: Any?) {
        guard capabilities.canToggleLineNumbers else { return }
        store.showLineNumbers.toggle()
        refreshUIState()
    }

    /// View メニュー > ソース表示トグル(⌘U)。レンダリング表示とソース表示を往復する。
    /// ⌘1 / ⌘2 の「指定」に対し、こちらは「往復」で動作が違うため両方を残している。
    @objc func toggleSourceView(_ sender: Any?) {
        documentPresenter.toggleSourceView()
    }

    /// View メニュー > レンダリング / ソース(⌘1 / ⌘2)。差分の有無は保ったまま表示の側を選ぶ。
    /// どちらの側の項目かは NSMenuItem.tag が運ぶ(項目ごとに別セレクタを生やさない)。
    @objc func selectDisplayMode(_ sender: Any?) {
        guard let tag = (sender as? NSMenuItem)?.tag, let side = ModeSegments.side(menuItemTag: tag) else { return }
        selectSide(toSource: side.isSourceMode)
    }

    /// View メニュー > 変更を表示(⌘3)/ ツールバーの差分ボタン。いまの側のまま差分をオン・オフする。
    @objc func toggleDiff(_ sender: Any?) {
        documentPresenter.toggleDiff()
    }

    /// View メニュー > 比較基準。どの基準かは NSMenuItem.tag が運ぶ。
    /// 書き込み口はサイドバーの▾と同じ `setComparisonTarget` の 1 本。
    @objc func selectComparisonTarget(_ sender: Any?) {
        guard let tag = (sender as? NSMenuItem)?.tag,
              let target = ComparisonTargetPresentation.target(menuItemTag: tag) else { return }
        documentPresenter.setComparisonTarget(target)
    }

    /// View メニュー > 差分を左右に並べる(⌘\\)。インラインと左右分割を切り替える。
    @objc func toggleDiffLayout(_ sender: Any?) {
        guard capabilities.canToggleDiffLayout else { return }
        diffPresenter.toggleLayout()
        // ツールバーの差分ボタンはこの値をアイコンで映すが、view ベースのアイテムは
        // 状態変化で自動更新されない。設定はアプリ全体共有なので、自窓だけでなく
        // 全窓を再同期する(委譲先: ViewerWindowManager)。
        delegate?.viewerWindowDidToggleDiffLayout(self)
    }

    /// View > Bookmark / ツールバーのブックマークボタン。現在ファイルのブックマーク状態を切り替える。
    @objc func toggleBookmark(_ sender: Any?) {
        guard capabilities.canBookmark, let fileURL else { return }
        bookmarkStore.toggle(fileURL)
        refreshUIState()
    }

    /// 現在ファイルがブックマーク済みかどうか。ツールバー・View メニューの表示に使う。
    var isBookmarked: Bool {
        fileURL.map(bookmarkStore.isBookmarked) ?? false
    }

    /// View > Back。ファイル履歴を 1 つ戻る。
    @objc func goBack(_ sender: Any?) {
        navigateHistory(by: -1)
    }

    /// View > Forward。ファイル履歴を 1 つ進む。
    @objc func goForward(_ sender: Any?) {
        navigateHistory(by: 1)
    }

    /// View > 本文へフォーカス（⌘→）。キー割り当ての理由は
    /// `MainMenuBuilder.addFocusTraversalItems` の doc を参照。
    @objc func focusContentSurface(_ sender: Any?) {
        documentCommands.focusSurface()
    }

    /// サイドバーへフォーカス（⌘← と空タブからの置き換え）。畳んでいれば何もしない（見えない一覧が矢印キーを受ける）。
    @objc func focusSidebar(_ sender: Any?) {
        guard sidebarCollapsible?.resolvedSidebarCollapsed == false else { return }
        fileListModel.tableFocuser.focus()
    }

    /// AppKit からの有効判定要求の受け口。対応表は `ViewerMenuValidator` にある。
    @objc func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        ViewerMenuValidator.validate(menuItem, source: self)
    }
}
