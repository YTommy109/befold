import BefoldKit
import Foundation

/// ソース表示へ重ねる git 差分の状態。本文とレイアウトは必ず一緒に動くため
/// 1 つの値として持つ(片方だけ送られて、旧レイアウトで新しい差分が描かれるのを防ぐ)。
public struct DiffState: Equatable, Sendable {
    public let text: String?
    public let layout: ViewerDiffLayout
    /// 差分取得が飛行中で「差分あり/なし」がまだ確定していないか。
    /// true の生成経路は `.pending` だけに絞る(本文あり + 未確定という
    /// 不正な組み合わせを型として作れなくする)。
    public let isPending: Bool

    public init(text: String?, layout: ViewerDiffLayout) {
        self.text = text
        self.layout = layout
        isPending = false
    }

    private init(text: String?, layout: ViewerDiffLayout, isPending: Bool) {
        self.text = text
        self.layout = layout
        self.isPending = isPending
    }

    /// 差分を出さない状態(確定)。
    public static let none = DiffState(text: nil, layout: .inline)

    /// 取得が飛行中でまだ確定していない状態。ContentUpdatePlanner はこの間、
    /// モード切替だけの再描画を見送って前の表示を残す(TASK-407)。
    public static let pending = DiffState(text: nil, layout: .inline, isPending: true)
}

/// JS へ送る切り詰め状態と表示行数のペア(render / appendChunk の引数に載る)。非切り詰め時の
/// 行数は 0 に正規化する(切り詰め有無だけが意味を持つ)。failed はチャンク
/// 読込エラーによる打ち切りを示す(通常の再描画経路からは常に false)。
public struct TruncationState: Equatable, Sendable {
    public let isTruncated: Bool
    public let lineCount: Int
    public let failed: Bool
    public init(isTruncated: Bool, lineCount: Int, failed: Bool) {
        self.isTruncated = isTruncated
        self.lineCount = isTruncated ? lineCount : 0
        self.failed = failed
    }

    /// JS へ渡す形。3 つのフィールドを呼び出し側で手ばらしすると、
    /// フィールドが増えたときに渡し漏れる。
    public var snapshot: ViewerRenderOptions.Truncation {
        .init(isTruncated: isTruncated, lineCount: lineCount, failed: failed)
    }
}

/// 描く文書。パス(相対リソースの基準・直接 HTML のロード先)と、ホストの文書 ID の組。
/// ID はホストが窓の中で振る番号で、リネームでは変わらない。描画は同じ文書かを ID で判定し
/// (`RenderedStateMirror.isFileOrModeSwitch`)、ID が無ければパスで判定する。
/// ID に既定値を持たせないのは、渡し忘れを「ID を持たないホスト」と区別できなくなるため。
public struct RenderDocument: Equatable, Sendable {
    public let url: URL?
    public let documentID: Int?

    public init(url: URL?, documentID: Int?) {
        self.url = url
        self.documentID = documentID
    }
}

/// `applyRender` の引数をまとめた入力。
/// generation は呼び出し時点の contentUpdateGeneration のスナップショット。画像埋め込み
/// (MainActor 外)から戻った際にこの値と現在値を比較し、後続の updateContent 呼び出しに
/// 追い越されていないかを確認する。
struct RenderRequest: Equatable {
    let content: String
    let contentRevision: Int
    let fileType: FileType
    let filePath: URL?
    let documentID: Int?
    let isSourceMode: Bool
    let showLineNumbers: Bool
    let truncation: TruncationState
    let generation: Int
}

/// `applyAppend` の引数をまとめた入力。`RenderRequest` 参照。
struct AppendRequest: Equatable {
    let chunk: String
    let contentRevision: Int
    let fileType: FileType
    let filePath: URL?
    let isSourceMode: Bool
    let truncation: TruncationState
    let generation: Int
}

/// `DiffState` / `TruncationState` は ViewerRenderer のネスト型として公開してきた。
/// 呼び出し側(`befold` の ViewerWebView / ViewerContentView)を巻き込まずに宣言だけを
/// トップレベルへ出すため、旧名を typealias で残す。
public extension ViewerRenderer {
    typealias DiffState = BefoldRenderKit.DiffState
    typealias TruncationState = BefoldRenderKit.TruncationState
}
