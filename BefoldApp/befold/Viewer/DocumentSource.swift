import BefoldKit
import Foundation

/// 窓が表示する文書の読み込みと監視。要求中の URL を持ち、内容をバックグラウンドで読み、
/// 着地した結果を `contentState`(`ViewerContentState`)へ書く。対象ファイルの監視・
/// リネームの追従・削除の確定もここが持つ(TASK-947.4)。
///
/// 表示モードや倍率などの提示状態は持たない(それは `ViewerStore`)。読み込みが
/// 提示状態に触る箇所も無い: ファイル切替で前のファイルの差分を捨てるのは
/// `ViewerDocumentPresenter.openDocument` が行う。
///
/// 責務ごとに 3 ファイルへ分かれている。このファイルが要求中の URL・生成・close を持ち、
/// `DocumentSource+Loading` が読み込み経路、`DocumentSource+FileWatching` が監視・
/// リネーム・削除検知を担う。窓ごとに 1 個で、窓(`ViewerWindowController.source`)が持つ。
@MainActor
final class DocumentSource {
    /// debounceDelay を引数に含めることで、削除確定のグレース期間の導出元
    /// (watcherDebounceDelay)と実際に watcher が使う debounce を型で一致させる
    /// (呼び出し側の「揃える」努力に頼らない)。
    typealias WatcherFactory = @MainActor @Sendable (
        URL,
        TimeInterval,
        @escaping @MainActor @Sendable () -> Void,
        (@MainActor @Sendable (URL) -> Void)?
    ) -> FileWatching

    /// チャンクリーダーの生成(ファイルを開いて先頭をプローブする)はバックグラウンドの
    /// 読み込みタスクから呼ばれるため、メインアクター隔離にしない。
    typealias ChunkedReaderFactory = ViewerLoadPipeline.ChunkedReaderFactory

    /// **要求中の URL**: いま読み込もうとしている(読み込みを終えた)文書。openFile と監視の
    /// リネームで即時に進み、窓の層は文書の URL をここからだけ読む(二重に持たない)。
    /// 着地した URL(`ViewerContentState.filePath`)とは別物で、あちらは内容・種別と同時に
    /// 読み込みの着地でだけ進む。切替直後の新旧のずれは仕様(中間状態を描かないため)。
    /// 文書を持たずに開いた窓では最初の open まで nil で、一度開いたら nil に戻らない。
    private(set) var requestedURL: URL?
    /// requestedURL の文書の、窓内での ID(`DocumentRecord.documentID`)。open で受け取り、監視の
    /// リネームでは保つ(同じ文書のまま)。着地時に `contentState.documentID` へ確定する。
    private(set) var requestedDocumentID: Int?

    /// 要求中の URL を差し替える唯一の入口。値(パスのバイト列)は変えずに、
    /// 文字列の裏打ちだけ native な連続 UTF-8 へ揃える。
    ///
    /// 開く対象は CLI 引数・セッション復元・Quick Open・フォルダー解決(resolveFileToOpen)と
    /// 出所がばらばらで、FileManager 由来のものは NSString 裏打ちのまま入ってくる。
    /// この URL はサイドバーの選択や一覧の行と突き合わされ、URL のハッシュ・等値を通る。
    /// 消費側それぞれが防御的に揃え直すのではなく、文書 URL の保持先であるここで
    /// 1 度だけ揃える(TASK-279)。
    /// 呼んでよいのは `DocumentSource+FileWatching` の openFile / handleRename だけ。
    /// documentID は同時に差し替える文書 ID(リネームでは今の値をそのまま渡す)。
    func setRequest(_ url: URL, documentID: Int?) {
        requestedURL = url.nativeBackedFileURL
        requestedDocumentID = documentID
        requestedFileType = FileType(url: url)
    }

    /// requestedURL が指す読み込み対象ファイルの種別。setRequest で requestedURL と
    /// 同時に即時更新する内部値。バックグラウンド読み込み(loadContent → performLoad)へ渡すために使い、
    /// 公開の fileType とは異なりロード完了を待たない。
    /// 公開 fileType は apply() 内で filePath / content と同時にのみ更新する
    /// (filePath だけ先行して変わると、旧ファイルの fileType に新ファイルの filePath が
    /// 組み合わさった中間状態が描画されてしまうため)。
    private(set) var requestedFileType: FileType = .mmd

    /// 開いているファイルが rename / move されたときに旧 URL と新 URL を通知する。
    /// ウィンドウ側がタイトル・representedURL・セッション記録・per-file 状態の移行を
    /// 更新するために使う。旧 URL は要求中の URL(requestedURL)の直前の値であり、
    /// ウィンドウ側で別途保持しないよう通知に含める。
    var onFileRenamed: ((_ oldURL: URL, _ newURL: URL) -> Void)?

    /// 監視中のファイルが削除されたことが確定したときに呼ばれるコールバック。
    /// グレース期間(1 秒)中に再作成されなかった場合に発火する。
    var onFileGone: (@MainActor @Sendable () -> Void)?

    /// 開いたままのファイルが内容を再読込した(FileWatcher 経由の変更検知・rename)ときに
    /// 呼ばれるコールバック。rejectReason / showsCodeContent など読み込みが
    /// 確定させた表示状態を、AppKit ツールバー側に追従させるために使う。
    /// 読み込みは非同期のため、openFile / 監視コールバックからは遅れて発火する。
    var onContentReloaded: (() -> Void)?

    /// 実行中の非同期読み込みタスク。テストと loadMoreLines のエラー復旧が完了を待つために公開する。
    /// 差し替えてよいのは `DocumentSource+Loading` の loadContent と close だけ。
    var loadTask: Task<Void, Never>?

    /// 読み込みの世代番号。loadContent が予約されるたびに進み、
    /// 追い越された古い読み込み結果(stale outcome)の適用を防ぐ。
    /// 進めてよいのは `DocumentSource+Loading` の loadContent だけ。
    var loadGeneration = 0

    /// 削除確定のグレース期間を持つ係。張り直しは `DocumentSource+FileWatching` が行う。
    let fileGoneWatchdog: FileGoneWatchdog

    /// 読み込みが確定させた表示状態。窓ごとに 1 つで、生成後は差し替えない
    /// (差し替えると SwiftUI の観測が切れる)。書き手はこの型だけで、`ViewerStore` は
    /// 同じ実体を init で受けて読む(窓の組み立てが `contentState` を渡す)。
    let contentState = ViewerContentState()

    /// 監視は `DocumentSource+FileWatching` が張り替え、close がこのファイルで止める。
    var fileWatcher: FileWatching?
    let makeWatcher: WatcherFactory
    /// makeWatcher(openFile 時)へ渡す debounce 間隔。グレース期間の導出元でもある。
    let watcherDebounceDelay: TimeInterval
    let makeChunkedReader: ChunkedReaderFactory
    /// 注入された fileReader。ウィンドウ層(ViewerWindowController)が pathResolver の構築に
    /// 同一インスタンスを共有できるよう、fileExists 越しだけでなく直接公開する。
    let fileReader: any FileReading
    let contentLoader: ContentLoader

    /// 要求中の文書に内容が着地しているか(着地した URL が要求中の URL と同じか)。
    /// 切替直後から着地までは false。差分の表示を未確定にする判定に使う(TASK-942)。
    var isRequestLanded: Bool {
        contentState.filePath == requestedURL
    }

    /// 一度でも文書を開いたか(要求中の URL があるか)。読み込みの着地前でも true。
    /// 窓は `PresentationIntent` へ「文書を持つか」として渡す(TASK-944.1)。
    func hasRequest() -> Bool {
        requestedURL != nil
    }

    /// - Parameter watcherDebounceDelay: makeWatcher(openFile 時)へ渡す debounce 間隔。
    ///   fileGoneGracePeriod(この値の 5 倍)の導出にも使うため、実際に watcher が使う
    ///   debounce と乖離しない(WatcherFactory の引数として型で渡すため、値の不一致は起きない)。
    init(
        watcherFactory: WatcherFactory? = nil,
        watcherDebounceDelay: TimeInterval = FileWatcher.defaultDebounceDelay,
        fileReader: any FileReading = DefaultFileReader(),
        chunkedReaderFactory: ChunkedReaderFactory? = nil,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        makeWatcher = watcherFactory ?? { url, debounceDelay, onChange, onRename in
            FileWatcher(path: url, debounceDelay: debounceDelay, onChange: onChange, onRename: onRename)
        }
        self.watcherDebounceDelay = watcherDebounceDelay
        makeChunkedReader = chunkedReaderFactory ?? ViewerLoadPipeline.defaultChunkedReaderFactory
        self.fileReader = fileReader
        contentLoader = ContentLoader(fileReader: fileReader)
        // グレース期間は watcher の debounce から導出するため、テストで短い debounce を
        // 注入すれば自動的に短縮される(プロダクト既定 0.2s なら従来どおり 1.0s)。
        fileGoneWatchdog = FileGoneWatchdog(clock: clock, gracePeriod: watcherDebounceDelay * 5)
    }

    /// ファイル監視を停止し、リソースを解放する。
    func close() {
        loadTask?.cancel()
        loadTask = nil
        contentState.cancelLoading()
        fileGoneWatchdog.cancel()
        fileWatcher?.stop()
        fileWatcher = nil
    }
}
