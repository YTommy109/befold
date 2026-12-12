import Foundation

/// 本文の領域が提示している対象。ファイルなら文書の描画面、フォルダーなら
/// `FolderListingView`(その URL 直下の一覧)、空なら空タブの画面を出す。
///
/// 文書の URL はここに持たない。窓の現在 URL(`ViewerStore`)と二重にしないため。
/// `.file` を書くのは文書を持つ窓だけ(戻り先は `PresentationIntent` が文書の有無という
/// 事実を読んで決める)。
enum PreviewTarget: Equatable {
    case file
    case folder(URL)
    /// 文書を一度も開いていない窓(⌘T の空タブ・フォルダー窓の初期状態)。
    case empty

    /// フォルダー表示のときの対象ディレクトリ。ViewerContentView は
    /// 描画面を常駐させたまま一覧を重ねるため、switch ではなくこの値で分岐する。
    var folderURL: URL? {
        guard case let .folder(url) = self else { return nil }
        return url
    }

    /// 本文に文書を出しているか。本文の出し分け(`ViewerContentView`)と能力の導出
    /// (`ViewerWindowController.capabilities`)が同じこの 1 つを見る。
    var presentsDocument: Bool {
        self == .file
    }
}

/// 窓が本文に何を出すかの**意図**(ADR 0013)。本文の提示はこの値だけから決まる。
///
/// **書いてよいのは、利用者の操作を受けた入口だけ**——ファイルを開く・フォルダーを選ぶ・
/// フォルダーに入る・履歴を再生する。例外は、一覧を出しているフォルダーが外で消えたときに
/// 窓が戻り先へ書き直す 1 つ(`presentFileIfFolderVanished`)。書き手はすべて `ViewerWindowController` 側にある。
/// サイドバーの選択・一覧の行・展開の状態から導かない。かつての導出
/// (`PreviewTargetResolver`)は、行が非同期に届くまでの間「選択が一覧に無い」を
/// フォルダー提示と取り違え、ファイルを開いた直後の本文に一覧を重ねていた
/// (TASK-445 / TASK-468 / GitHub #794)。
///
/// **サイドバー側の型(`SidebarNavigator` とその協力型・`FileListModel`)へこのインスタンスを
/// 渡してはならない。** サイドバーの同期処理(一覧の取り直し・展開・レイアウト切り替え)が
/// 意図を書ける形になると、上の取り違えがそのまま戻る。サイドバーが提示を知る必要がある
/// 場面(履歴の記録)は `SidebarNavigatorHost.presentedTarget` の読み取りだけで足りる。
///
/// 初期値は窓の生成時に入口が決める(文書を開いた窓は `.file`、⌘T は `.empty`、
/// `befold <ディレクトリ>` は `.folder`)。「まだ分からない」状態は無い。
@MainActor
@Observable
final class PresentationIntent {
    private(set) var target: PreviewTarget

    /// 窓が文書を持つかという事実を読む口。フォルダー一覧が消えたときの戻り先
    /// (持てば `.file`、持たなければ空タブの画面 `.empty`)を決める(TASK-944.1)。
    /// 値を写して持たず、毎回読む(窓では `CurrentDocumentRef.hasDocument`。`fileURL` と同じ判定)。
    /// 既定値を持たせないのは、渡し忘れが「常に文書がある」へ静かに倒れる形を作らないため。
    @ObservationIgnored private let hasDocument: () -> Bool

    init(_ initial: PreviewTarget, hasDocument: @escaping () -> Bool) {
        target = initial
        self.hasDocument = hasDocument
    }

    /// 意図が変わったときに呼ばれる。ツールバーの view ベースアイテムは validate を
    /// 通らないため、ここを再同期の契機にする(ADR 0002)。
    @ObservationIgnored var onChange: (() -> Void)?

    /// 意図を書く。同じ値なら何もしない(再同期を増やさない)。
    func present(_ newTarget: PreviewTarget) {
        guard newTarget != target else { return }
        target = newTarget
        onChange?()
    }

    /// 一覧を出しているフォルダーが削除・改名で無くなっていたら、戻り先へ戻す(TASK-930.7)。
    /// ディレクトリ監視は無いので、窓が外部の変更を拾う契機(キー復帰)で、サイドバーを
    /// 取り直す**前**に呼ぶ。
    func presentFileIfFolderVanished() {
        presentExisting(target)
    }

    /// `present` と同じだが、フォルダーが無くなっていれば戻り先を書く。履歴の再生は記録した
    /// フォルダーが消えていてもその一覧を書こうとするので、ここを通す(TASK-930.7)。
    /// 判定はディレクトリが実在するかという事実で行い、サイドバーの行や取得の成否は見ない。
    /// stat 1 回をメインで同期に行う(キー復帰と再生は高頻度の経路ではなく、
    /// `performFileSwitch` の存在確認と同じ扱い)。
    ///
    /// 戻り先は呼んだ時点の文書の有無で決める。履歴の再生は文書の切替を済ませてから
    /// ここを呼ぶので、切替で文書が入った窓は `.file` へ戻る。
    func presentExisting(_ newTarget: PreviewTarget) {
        guard let folder = newTarget.folderURL, !DirectoryLister.isDirectory(folder) else { return present(newTarget) }
        present(hasDocument() ? .file : .empty)
    }
}
