import BefoldKit
import Foundation

/// ウィンドウイベント(クローズ・rename・ファイル切替・キー化)を受けて、
/// セッション・履歴・ブックマークを追随させる。
///
/// `ViewerWindowManager` から切り出した独立の型。ウィンドウの生成と保持
/// (どの窓を開くか・どこに置くか)と、開閉に伴う記録の追随
/// (セッション・最近使った項目・ブックマーク)は別の関心で、後者はウィンドウを
/// 作らない。台帳の実体はマネージャが持ち、こちらは閉じた窓の `detach` だけを呼ぶ。
/// ファイル切替・リネームでは台帳を書き換えない(窓の今の `fileURL` から引くため / TASK-947.1)。
@MainActor
final class ViewerWindowSessionSync: ViewerWindowControllerDelegate {
    /// 台帳と各ストアの所有者。マネージャがこの型を保持するため unowned。
    private unowned let manager: ViewerWindowManager

    init(manager: ViewerWindowManager) {
        self.manager = manager
    }

    /// url を表示しているウィンドウが 1 つも残っていなければ、セッション記録から閉じたことにする。
    ///
    /// 同一ファイルを複数ウィンドウで開くことを許しているため、
    /// 閉じる/切り替えるたびに無条件で noteClosed を呼ぶと、まだ表示している窓が残っていても
    /// セッション集合とアクティブ記録から消える(TASK-412)。参照が残っているかの判定は
    /// 台帳の走査で足りるので、SessionStore 側に参照カウントは持たせない。
    /// close 経路と切替・リネームの経路が別々の判定を持たないよう、必ずここを通す。
    /// 切替・リネームでは delegate の時点で窓の `fileURL` が新しい URL になっているので、
    /// 移った窓自身は旧 URL の残りに数えられない。
    ///
    /// **スライド窓は数に入れない**(TASK-612)。復元の対象外(`isRestorable == false`)なので、
    /// 通常窓を閉じてスライド窓だけが残った状態は「復元するものが無い」= 閉じたことにする。
    /// 逆にスライド窓を閉じても、通常窓が残っていれば記録は消さない。
    private func noteClosedIfNoWindowRemains(for url: URL) {
        let remaining = manager.controllers(showing: url)
        guard !remaining.contains(where: \.kind.isRestorable) else { return }
        manager.sessionStore.noteClosed(url)
    }

    /// 「開いた」記録の唯一の入口(TASK-612)。セッション(`isRestorable`)と利用履歴
    /// (`recordsUsageHistory`。判定は `RecentDocumentsStore` が持つ)は別の述語で決まるが、
    /// どちらも窓の種別から決まるので、呼び出し側が片方だけ書けない形にする。
    /// 新規オープン(`openViewer`)とファイル切替(`recordDocumentChange`)がここを通る。
    func noteOpened(_ url: URL, in controller: ViewerWindowController) {
        if controller.kind.isRestorable {
            manager.sessionStore.noteOpened(url)
        }
        manager.recentDocumentsStore.noteOpened(url, kind: controller.kind)
    }

    /// rename / switch に伴うセッション・履歴・ブックマークの更新。台帳は書き換えない。
    ///
    /// rename 固有の付け替え(旧パス → 新パス)を先に済ませ、**「開いた」記録は両分岐とも
    /// 最後に `noteOpened(_:in:)` で行う**(TASK-616)。rename 分岐だけが
    /// `sessionStore.noteOpened` を直接呼ぶ形にすると、唯一の入口という宣言が同じ関数の中で
    /// 破れる。`RecentDocumentsStore.noteRenamed` は内部で `noteOpened` を呼ぶが、
    /// moveToFront は冪等なので 1 回多く通っても結果は同じ。
    ///
    /// 順序の制約: `sessionStore.noteRenamed` はアクティブ記録を旧パスから新パスへ書き換える。
    /// 旧パスと一致するアクティブ記録を消す `noteClosedIfNoWindowRemains` より**前**に置く。
    ///
    /// 文書を持たずに開いた窓の最初の切替(`oldURL` が nil)は、閉じた記録が無く、
    /// 「開いた」記録だけになる(TASK-944.1)。
    private func recordDocumentChange(
        _ controller: ViewerWindowController,
        from oldURL: URL?,
        to newURL: URL,
        isRename: Bool
    ) {
        defer { noteOpened(newURL, in: controller) }
        guard let oldURL else { return }
        if isRename {
            if controller.kind.isRestorable {
                manager.sessionStore.noteRenamed(from: oldURL, to: newURL)
            }
            manager.recentDocumentsStore.noteRenamed(
                from: oldURL, to: newURL, kind: controller.kind
            )
            manager.shared.bookmarkStore.noteRenamed(from: oldURL, to: newURL)
        }
        noteClosedIfNoWindowRemains(for: oldURL)
    }

    /// 前面になった窓の記録。キー化とアプリ終了(`AppDelegate.applicationShouldTerminate`)が通る
    /// 唯一の口。文書を開いていない窓は記録しない。
    func noteActivated(_ controller: ViewerWindowController) {
        guard let fileURL = controller.fileURL else { return }
        manager.sessionStore.noteActivated(fileURL, kind: controller.kind)
    }

    // MARK: - ViewerWindowControllerDelegate

    func viewerWindowWillClose(_ controller: ViewerWindowController) {
        manager.recentRepositories.recordTabGroup(of: controller)
        manager.detach(controller)
        // 文書を開かないまま閉じた窓はセッションに載っていない。
        guard let fileURL = controller.fileURL else { return }
        noteClosedIfNoWindowRemains(for: fileURL)
    }

    func viewerWindow(_ controller: ViewerWindowController, didAdjustFrameTo descriptor: String) {
        manager.windowFrame.recordUserAdjustedFrame(descriptor, for: controller.kind)
    }

    func viewerWindowDidBecomeKey(_ controller: ViewerWindowController) {
        // 種別のゲートは SessionStore が持つ(TASK-616)。ここで `if` を書くと、同じストアを
        // 外から触る AppDelegate 側だけゲートを落とせてしまう。
        noteActivated(controller)
        // タブグループが壊れていない状態を観測できる唯一の契機。ここで記録しておかないと、
        // タブを複数開いたウィンドウの構成は close 時には既に失われている。
        manager.recentRepositories.recordTabGroup(of: controller)
        // タブ選択の変更は必ずそのタブがキーになる契機を伴うため、Window メニューの
        // 一覧の揃え直しもここへ相乗りさせる(タブ選択専用の通知は AppKit に無い)。
        manager.syncWindowsMenuMembership()
    }

    func viewerWindow(
        _ controller: ViewerWindowController, didRenameFrom oldURL: URL, to newURL: URL
    ) {
        recordDocumentChange(controller, from: oldURL, to: newURL, isRename: true)
    }

    func viewerWindow(
        _ controller: ViewerWindowController, didSwitchFileFrom oldURL: URL?, to newURL: URL
    ) {
        recordDocumentChange(controller, from: oldURL, to: newURL, isRename: false)
    }

    func viewerWindowDidToggleDiffLayout(_ controller: ViewerWindowController) {
        manager.display.refreshAllToolbars()
    }
}
