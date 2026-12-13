import BefoldKit
import Foundation

/// 窓 1 つ分の `.git/index` の監視。add / commit / checkout など index を動かす操作を検知する。
/// ウォッチャそのものはアプリで 1 つのハブ(`GitIndexWatchHub`)が持ち、ここは購読を 1 つ持つ
/// (TASK-947.5)。
///
/// 監視対象は git 状態を取得して初めて判明するため、取得のたびに `update(indexURL:)` を
/// 呼び、**対象パスが変わったときだけ**購読を張り替える。毎回張り替えると、ディレクトリ移動の
/// たびに購読の解除と登録を繰り返すことになる。
///
/// index そのものだけでなく、その親(`.git` ディレクトリ)への書き込みでも通知が来る
/// (`FileWatcher` はアトミック保存に追従するため親ディレクトリも見ている)。
/// 通知の受け手が `.onlyIfIndexChanged` で問い合わせることで、`.git` 配下の無関係な
/// 書き込みでは git を起こさない。
@MainActor
final class GitIndexWatch {
    private let hub: GitIndexWatchHub
    private let onChange: @MainActor @Sendable () -> Void
    private var subscription: GitIndexWatchHub.Subscription?
    /// 現在監視中のパス。同じパスへの張り直しを避ける判定に使う。
    private var watchedPath: String?

    init(
        hub: GitIndexWatchHub,
        onChange: @escaping @MainActor @Sendable () -> Void
    ) {
        self.hub = hub
        self.onChange = onChange
    }

    /// 監視を最新の対象へ合わせる。`nil`(git 管理外)なら監視を止める。
    func update(indexURL: URL?) {
        guard let indexURL else { return stop() }
        let path = indexURL.normalizedPathKey
        guard path != watchedPath else { return }
        subscription?.cancel()
        watchedPath = path
        subscription = hub.subscribe(indexURL: indexURL, onChange: onChange)
    }

    func stop() {
        subscription?.cancel()
        subscription = nil
        watchedPath = nil
    }
}
