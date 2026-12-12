import Foundation

/// 描画のたびに `render()` の第 4 引数として渡す表示オプションのスナップショット（TASK-946.3）。
///
/// 以前は `setLineNumbers` / `setViewMode` / `setDiff` などの個別のセッターを、送信済み
/// ミラーとの差分だけ送ってから render を呼んでいた。JS は「直後に必ず render が来る」
/// 順序に頼り、Swift はミラーの確定漏れで値を送り損ねた（TASK-320 → 334 → 336）。
/// 毎回まとめて渡せば、送ったかどうかを Swift が覚えておく必要が無くなる。
public struct ViewerRenderOptions: Encodable, Equatable, Sendable {
    /// 段階読み込みの状態。追記（`appendChunk` の第 4 引数）でも同じ形で渡す。
    public struct Truncation: Encodable, Equatable, Sendable {
        public let isTruncated: Bool
        public let lineCount: Int
        /// チャンク読込エラーで打ち切られたか。true のとき、バナーは
        /// 「続きを読み込む」ではなく「読込エラー」の表示になる。
        public let failed: Bool

        /// 非切り詰め時の行数は 0 に正規化する(`TruncationState` と同じ規則。切り詰め有無だけが意味を持つ)。
        public init(isTruncated: Bool, lineCount: Int, failed: Bool) {
            self.isTruncated = isTruncated
            self.lineCount = isTruncated ? lineCount : 0
            self.failed = failed
        }
    }

    public let mode: ViewerBridge.ViewMode
    public let lineNumbers: Bool
    /// ソース表示へ重ねる unified diff。nil は差分表示をしない。
    public let diff: String?
    public let diffLayout: ViewerDiffLayout
    public let truncation: Truncation
    /// この render が表示する文書のパス（`normalizedPathKey`）。JS は render 開始時に採用し、
    /// 以後の per-file な通知（スクロール位置・倍率）の保存キーにする（TASK-393）。
    public let docPath: String?
    /// 描画後に復元するスクロール位置。nil は復元しない（JS は描画直前の位置を保つ）。
    public let restoreScroll: Double?

    public init(
        isSourceMode: Bool, showLineNumbers: Bool, diff: String?, diffLayout: ViewerDiffLayout,
        truncation: Truncation, docURL: URL?, restoreScroll: Double?
    ) {
        mode = ViewerBridge.ViewMode(isSourceMode: isSourceMode)
        lineNumbers = showLineNumbers
        self.diff = diff
        self.diffLayout = diffLayout
        self.truncation = truncation
        docPath = docURL?.normalizedPathKey
        // 非有限値は JSON にできず、スナップショットごと送れなくなるため先頭へ倒す。
        self.restoreScroll = restoreScroll.map { $0.isFinite ? $0 : 0 }
    }
}
