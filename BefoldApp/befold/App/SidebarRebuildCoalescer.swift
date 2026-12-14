import Foundation

/// 子リストの着地ごとの組み直しを、同じ時期に届いたぶんで 1 回へまとめる予約(TASK-637)。
///
/// `SidebarTreePresenter` から分けてあるのは、予約の寿命(取り消し・走り始めでの解除・
/// テスト用の待ち)が行の組み立てとは別の関心だから。組み直しの中身は持たず、
/// `schedule(_:)` の呼び出し元が渡す。
///
/// 組み直しは全行の組み立てで、700 行で 1 回約 12ms(実測)。着地ごとに組み直すと、
/// レビュー表示で 400 フォルダーを一度に開いたとき 400 回走り、全行が揃うまで約 3.8 秒
/// かかった。まとめると 80ms(`.tmp` の 400 変更フォルダーのリポジトリで実測)。
/// 組み直しは次のメインアクター実行へ遅れるが、読むのはその時点の `lastListing` なので
/// 古い材料で組むことはない。
@MainActor
final class SidebarRebuildCoalescer {
    /// 予約中の組み直し。nil なら予約なし。本体は同期処理だけなので、走り始めた時点で
    /// nil に戻しても、他の誰かが「走り途中」を観測することはない。
    ///
    /// 寿命は `SidebarTreePresenter` の `expansion` と同じで、`invalidateExpansion` が取り消して
    /// 捨てる(TASK-649)。残すと、展開を捨てた後に予約済みの組み直しが走り、`lastReveal` の
    /// 無い状態でレビュー表示の規則を通って、捨てた展開を全件開き直す。
    /// 同期の組み直し(`applyRows`)も、先に組んで用済みになった予約を捨てる(TASK-655)。
    private(set) var pending: Task<Void, Never>?

    /// 組み直しが予約中か。`pending` の寿命をテストが測るための読み取り窓。
    var isPending: Bool {
        pending != nil
    }

    /// 予約した組み直しが走り始める前に待つもの。**テスト専用**で、本番は常に nil。
    ///
    /// 着地(予約)と予約の実行はどちらもメインアクターの別ジョブで、間にテストが入れる
    /// 保証は無い。譲りの回数で「予約中」を捕まえる形は負荷次第で落ちた(TASK-661)ので、
    /// テストはここで予約を止めておいてから観測する。
    var hold: (@MainActor () async -> Void)?

    /// 予約を取り消して捨てる。
    func cancel() {
        pending?.cancel()
        pending = nil
    }

    /// 組み直しを予約する。既に予約があれば何もしない(そちらが走るときの材料で組むため)。
    func schedule(_ rebuild: @escaping @MainActor () -> Void) {
        guard pending == nil else { return }
        pending = Task {
            await self.hold?()
            // 取り消された予約は `pending` を触らない。既に次の予約が入っていれば
            // それを消してしまう。
            guard !Task.isCancelled else { return }
            self.pending = nil
            rebuild()
        }
    }
}
