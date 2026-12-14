import BefoldKit
import Foundation

/// 状態取得の結果。バッジ描画用のマップと、更新契機に使う `.git/index` の実パスを返す。
struct GitStatusResult: Equatable, Sendable {
    var statuses: [String: GitFileStatus] = [:]
    /// 監視すべき `.git/index` のパス。git 管理外・取得失敗時は nil。
    var indexURL: URL?
    /// 解決できたリポジトリのルート。git 管理外なら nil。
    ///
    /// 「変更が 1 つも無いリポジトリ」と「git 管理外」はどちらも `statuses` が空になるため、
    /// 呼び出し側は空かどうかでは区別できない。区別できないと、綺麗なリポジトリで
    /// 「変更のみ表示」が黙って無効化される(TASK-285)。
    var repositoryRoot: URL?
    /// 親リポジトリの `git status` では配下を答えられない境界のルート。
    /// 詳細は `GitStatusSnapshot.indeterminateRoots`。
    var indeterminateRoots: Set<String> = []
    /// 取得に使った比較基準の解決結果。ツールバーのラベルとメニューの出し分けが読む。
    var comparison: GitComparisonResolution?

    static let empty = GitStatusResult()

    /// スナップショットと解決済みルートから結果を組み立てる。
    ///
    /// **フィールドを個別に写す経路をここ 1 本に畳んである。** 以前は取得直後と
    /// キャッシュ再利用の 2 箇所で個別に詰めており、フィールドを足したときに
    /// 片方だけ埋める取り残しが起きる形だった(TASK-320 と同型)。
    init(snapshot: GitStatusSnapshot, repositoryRoot: URL) {
        statuses = snapshot.statuses
        indexURL = snapshot.indexURL
        self.repositoryRoot = repositoryRoot
        indeterminateRoots = snapshot.indeterminateRoots
        comparison = snapshot.comparison
    }

    /// 取得できなかった場合(ルートだけ分かっている・git 管理外)に使う。
    init(repositoryRoot: URL? = nil) {
        self.repositoryRoot = repositoryRoot
    }
}

/// 状態を取り直す条件。
enum GitStatusRefreshPolicy: Sendable {
    /// 常に取り直す。作業ツリーの編集は `.git/index` を動かさないため、
    /// ユーザー操作・表示中ファイルの保存を契機にする場合はこちら。
    case always
    /// `.git/index` の fingerprint が前回取得時から変わっているときだけ取り直す。
    /// `.git` 配下の書き込み(index 以外の一時ファイル等)で無駄に git を起こさないための門番。
    case onlyIfIndexChanged
}

/// リポジトリルート単位で `GitStatusSnapshot` をキャッシュし、全ウィンドウで共有する。
///
/// 先例は `WorktreeCatalog`(@MainActor キャッシュ + `withBlockingWork` で libgit2 の status 取得 +
/// 結果だけをメインアクターへ反映)。`GitCommandFileIndex` の `NSLock` 直列化は踏襲しない。
/// メインアクター上でロックを握って libgit2 の(ディスク I/O を伴う)同期呼び出しを待つ形になり噛み合わないため。
/// 同一ルートへの要求が重なった場合は実行中のタスクへ相乗りして status 取得の重複を畳む。
@MainActor
@Observable
final class GitStatusStore {
    /// キャッシュと合流の単位。**ルートだけでは足りない**: 比較基準が窓ごとに違うため、
    /// 窓 A の基準で取ったスナップショットを窓 B へ返してしまう
    /// (`GitStatusStoreTests.doesNotFoldRequestsWithDifferentTargets` ほかが守る)。
    private struct Key: Hashable {
        let root: String
        let target: GitComparisonTarget
    }

    /// (ルート, 基準) → 直近のスナップショット。
    private var cache: [Key: GitStatusSnapshot] = [:]
    /// 実行中の取得タスク。同じ (ルート, 基準) への要求はここへ相乗りする。
    @ObservationIgnored
    private var inFlight: [Key: Task<GitStatusSnapshot?, Never>] = [:]
    /// git 状態の取得元。テストは実リポジトリを避けるため差し替える。
    @ObservationIgnored
    private let reader: any GitStatusReading
    /// ディレクトリが属するリポジトリの作業ツリールートを解決する。
    ///
    /// 本番では全ウィンドウ共有の `gitFileIndex` を渡す(Store が独自に `GitRepository` を
    /// 生成してルート解決を重ねない、というリポジトリ規約に従う)。既定は常に nil を返す
    /// 無効化実装で、注入し忘れたテストが実リポジトリを開かないことを保証する。
    @ObservationIgnored
    private let resolveRepositoryRoot: @Sendable (URL) -> URL?
    /// 要求が実行中の取得(`inFlight`)へ合流した直後に呼ぶ。本番では何もしない。
    ///
    /// テストが「2 本目が合流した」ことを待ってから 1 本目を完了させるためにある。外から見える
    /// 状態(ルート解決が終わった等)で代用すると、2 本目が inFlight を確かめる前に 1 本目が
    /// 完了して inFlight を消す順序を排除できず、TSan の遅さで畳み込みのテストが落ちた(TASK-956)。
    @ObservationIgnored
    private let didJoinInFlight: @MainActor () -> Void

    init(
        reader: any GitStatusReading = GitStatusReader(),
        resolveRepositoryRoot: @escaping @Sendable (URL) -> URL? = { _ in nil },
        didJoinInFlight: @escaping @MainActor () -> Void = {}
    ) {
        self.reader = reader
        self.resolveRepositoryRoot = resolveRepositoryRoot
        self.didJoinInFlight = didJoinInFlight
    }

    /// directory が属するリポジトリの状態を取得する。git 管理外・取得失敗なら空を返す。
    ///
    /// ルート解決と git 実行はどちらもメインアクターの外で行い、結果だけを戻す。
    /// 呼び出し側(SidebarNavigator)は世代ガードで古い結果を捨てる。
    func statuses(
        forDirectoryAt directory: URL, target: GitComparisonTarget, policy: GitStatusRefreshPolicy = .always
    ) async -> GitStatusResult {
        let resolveRepositoryRoot = resolveRepositoryRoot
        guard let root = await withBlockingWork({ resolveRepositoryRoot(directory) })
        else { return .empty }
        // index が動いていないなら git を起こす理由がない。`.git` 配下への index 以外の
        // 書き込み(参照更新・一時ファイル)で status を連打しないための門番。
        if let reusable = await cachedResultIfIndexUnchanged(at: root, target: target, policy: policy) {
            return reusable
        }
        // ルートは解決できているため、status が空でも(取得失敗でも)リポジトリの事実は返す。
        guard let snapshot = await snapshot(forRepositoryAt: root, target: target) else {
            return GitStatusResult(repositoryRoot: root)
        }
        return GitStatusResult(snapshot: snapshot, repositoryRoot: root)
    }

    /// `.onlyIfIndexChanged` かつ前回取得時から `.git/index` が動いていなければ、
    /// キャッシュ済みの結果を返す(= git を起こさない)。それ以外は nil を返して取得へ進む。
    /// fingerprint の取得は stat 1 回だけだが、ネットワークボリュームでも詰まらないよう
    /// 他の git 呼び出しと同じくメインアクターの外で行う。
    private func cachedResultIfIndexUnchanged(
        at root: URL, target: GitComparisonTarget, policy: GitStatusRefreshPolicy
    ) async -> GitStatusResult? {
        guard policy == .onlyIfIndexChanged,
              let cached = cache[Key(root: root.normalizedPathKey, target: target)]
        else {
            return nil
        }
        let reader = reader
        let current = await withBlockingWork { reader.indexFingerprint(forRepositoryAt: root) }
        guard current == cached.indexFingerprint else { return nil }
        return GitStatusResult(snapshot: cached, repositoryRoot: root)
    }

    /// ルート単位のスナップショットを取り直す。取得できなければ(git を動かせなければ)nil。
    private func snapshot(forRepositoryAt root: URL, target: GitComparisonTarget) async -> GitStatusSnapshot? {
        let key = Key(root: root.normalizedPathKey, target: target)
        if let running = inFlight[key] {
            didJoinInFlight()
            return await running.value
        }
        let reader = reader
        let task = Task<GitStatusSnapshot?, Never> {
            await withBlockingWork { reader.status(forRepositoryAt: root, target: target) }
        }
        inFlight[key] = task
        let snapshot = await task.value
        inFlight[key] = nil
        // `.unavailable` 相当(nil)はキャッシュしない。答えが不明なだけであり、
        // キャッシュすると一時的な失敗で機能が固まったまま復帰しなくなる。
        if let snapshot { cache[key] = snapshot }
        return snapshot ?? cache[key]
    }
}
