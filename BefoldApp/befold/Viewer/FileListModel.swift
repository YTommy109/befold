import AppKit
import BefoldKit
import Foundation

/// サイドバーのファイル一覧と選択状態を保持する監視可能モデル。
/// リネームやディレクトリの変化に追従して一覧・選択を更新できるよう、
/// ウィンドウ側(ViewerWindowController)が参照型で保持して書き換える。
///
/// **この型から何が出せて何が固定かの判断**(閾値へ近づくたびに同じ調査を繰り返さない
/// ため。TASK-585 → TASK-604 → TASK-604.6 で 3 回目)。
/// - 出した: 表示 4 値 → `SidebarDisplayState`(書き込み口を 2 メソッドへ絞るのが本体で
///   行数削減は副次)、名前フィルター・スライドモード → `SidebarTransientState`
///   (境界は「保存値の対を持つか」)、スクロール追随 → `SidebarTableFocuser`
/// - 出せない: git 状態の反映は ADR 0003 が `applyGitStatus` 一本化を決めている
///   (判定は `FileListGitStatusGate` へ切れるが、観測対象へ書くのはこの型)。
///
/// **一覧・git 状態・展開済みの行は `Contents` 1 つの値で持ち、書き込みは `commit(_:)` の
/// 代入 1 本だけ**(TASK-947.6)。一覧の着地・git 状態の着地・子リストの着地の契機ごとに、
/// 値まるごとを 1 回代入する。属性ごとに書くと、一覧と保留中の git 状態の昇格のように同じ
/// 契機で変わる値が別々の書き込みになり、途中の組み合わせを観測者が見る。
@MainActor
@Observable
final class FileListModel {
    var currentDirectory: URL

    /// このウィンドウでこれまでにアクティブになった最上位のディレクトリ。
    /// パスコピー機能の相対パス基準として使う(SidebarNavigator.navigateToFolder が更新)。
    var rootDirectory: URL
    /// サイドバーに反映済みの中身。契機ごとに値まるごとを 1 回だけ渡す(型 doc を参照)。
    ///
    /// **観測の単位は一覧(`Listing`)と git 状態の 2 つに分けて保存する。** 1 つの stored に
    /// すると、行ごとに git 状態を読むバッジがフォルダーの展開のたびに全行で再評価され、
    /// 一覧の絞り込みも git 状態の着地のたびに走る(TASK-418 が抑えたコスト)。書き込み口は
    /// `commit(_:)` 1 本なので、2 つが別の契機で書かれることはない。
    struct Contents: Equatable {
        /// 一覧の側。いつも一緒に変わる。
        struct Listing: Equatable {
            /// 行(ツリー表示なら展開したフォルダーの子行も含む)。
            var entries: [FileListEntry]
            /// `entries` を列挙したディレクトリ。
            var directory: URL
            /// 列挙に失敗したか。
            var didFailListing = false
            /// 一覧が一度でも反映されたか。
            var hasLoadedEntries = false
        }

        var listing: Listing
        /// 表示中ディレクトリの git 状態。
        var gitStatus: SidebarGitStatus?
    }

    /// 反映済みの中身。保存先は下の 2 つで、書き込みは `commit(_:)` だけ。
    var contents: Contents {
        Contents(listing: listing, gitStatus: storedGitStatus)
    }

    private var listing: Contents.Listing
    private var storedGitStatus: SidebarGitStatus?

    /// サイドバーの一覧。反映は `setEntries(_:for:didFailEnumeration:)` だけを通す。
    var entries: [FileListEntry] {
        listing.entries
    }

    /// `entries` がどのディレクトリを列挙した結果か。`setEntries` の呼び出し元が
    /// 列挙時に確定させた値をそのまま持たせる。
    ///
    /// 絞り込みは `currentDirectory` ではなく **この値** と突き合わせる。移動要求は
    /// currentDirectory を先に進めるので、一覧が届くまでの間 currentDirectory と
    /// 手元の一覧は別のディレクトリを指す。currentDirectory で突き合わせると、その間だけ
    /// 「状態が別ディレクトリのもの」と判定されて絞り込みが外れ、直前のフォルダーの一覧が
    /// 全件表示される(TASK-293)。
    var entriesDirectory: URL {
        listing.directory
    }

    /// `entries` を、それを列挙したディレクトリと一緒に反映する。ディレクトリは
    /// 呼び出し元(SidebarNavigator.performListing)が列挙時に確定させたものをそのまま渡す。
    /// `currentDirectory` からの導出に頼ると、「currentDirectory を書き換える全箇所が
    /// 事前に listingGeneration を進めている」という呼び出し元側の不変条件に依存してしまう
    /// (TASK-298)。ここでは列挙した側の値を直接受け取ることで不変条件をローカルに閉じる。
    ///
    /// 一覧の着地と同じディレクトリに保留中の git 状態があれば、同じ値に入れて 1 回で書く。
    /// 前回と同じ値なら書かない(`commit(_:)`。TASK-532)。
    /// - Parameter didFailEnumeration: 列挙に失敗したか。行の有無とは別に運ぶ(TASK-410)。
    ///   畳んだ行と一緒に渡させることで、`entries` だけ更新して失敗の事実が前回のまま
    ///   残る経路を作らない。材料側の値は `DirectoryListing.didFailEnumeration`。
    func setEntries(_ newEntries: [FileListEntry], for directory: URL, didFailEnumeration: Bool) {
        var next = contents
        next.listing = Contents.Listing(
            entries: newEntries, directory: directory, didFailListing: didFailEnumeration, hasLoadedEntries: true
        )
        if case let .apply(promoted) = gitStatusGate.promote(entriesDirectoryKey: directory.normalizedPathKey) {
            next.gitStatus = promoted
        }
        guard commit(next) else { return }
        // 選択より遅れて届いた一覧に選択行が含まれる形(ツリー復元・選択復元)では、
        // 選択書き込み時のスクロール要求が空振りしている。新しい一覧で再試行させる。
        tableFocuser.retryPendingScroll()
    }

    /// 観測対象へ書く唯一の口。**同じ値なら代入しない**(TASK-532 / 646)。同じ結果の取り直しは
    /// ウィンドウ生成直後とキー化のたびにあり、素通しすると索引を毎回作り直して、行を引く
    /// 側が再評価される。辞書のストレージが入れ替わると、適用済み記録との比較も全量比較になる。
    ///
    /// 一覧と git 状態は、それぞれ変わったときだけ代入する(観測の単位を分けてあるため)。
    /// 索引は行が変わったときだけ作り直す。`onGitStatusChange` は両方の代入の後に呼ぶので、
    /// 購読者は一覧と git 状態が揃った値を読む。購読者はこの中から同期で呼ばれるので、
    /// そこから `setEntries` / `applyGitStatus` を同期で呼び返さないこと。
    /// - Returns: 書いたら true。
    @discardableResult
    private func commit(_ next: Contents) -> Bool {
        guard next != contents else { return false }
        let previous = contents
        if next.listing != previous.listing {
            listing = next.listing
        }
        if next.gitStatus != previous.gitStatus {
            storedGitStatus = next.gitStatus
        }
        if next.listing.entries != previous.listing.entries {
            entryIndex = FileListEntryIndex(entries: next.listing.entries)
        }
        if next.gitStatus != previous.gitStatus {
            onGitStatusChange?()
        }
        return true
    }

    /// 手元の一覧の列挙に失敗したか。空の一覧が「空だった」のか「読めなかった」のかを
    /// 分ける唯一の判断材料で、空状態の文言がこれを見る(TASK-410)。
    /// 更新経路は `setEntries` の 1 本に閉じる。
    var didFailListing: Bool {
        listing.didFailListing
    }

    /// `entries` を URL・パスキーから引くための索引。一覧の代入と同時に作り直す。
    ///
    /// 観測対象から外してはならない。行の引き当て(`entry(forPathKey:)` 等)を読む View は
    /// ここに依存を登録するので、外すと一覧が変わっても再描画されない。
    private var entryIndex: FileListEntryIndex

    /// 正規化パスキーから行を引く。引き当ての規則そのものは `FileListEntryIndex` が持ち、
    /// ここは索引(private)への委譲だけを行う。索引を直接公開しないのは、観測依存の
    /// 登録点を「モデルのメソッドを呼ぶ」1 通りに揃えておくため。
    func entry(forPathKey key: String) -> FileListEntry? {
        entryIndex.entry(forPathKey: key)
    }

    /// キーが一致する最初のフォルダー行の URL(`FileListEntryIndex` へ委譲)。
    func folderEntryURL(forKey key: String) -> URL? {
        entryIndex.folderEntryURL(forKey: key)
    }

    /// URL の正規化キーが一致する行の URL。無ければ元の URL(`FileListEntryIndex` へ委譲)。
    func matchingEntryURL(for url: URL) -> URL {
        entryIndex.matchingEntryURL(for: url)
    }

    /// 切替先が「いま出ている一覧から選べる」か。ここが真なら表示中フォルダーは動かさない。
    ///
    /// 判定をサイドバーのレイアウト(tree / drillDown)で分けてはならない。tree では展開した
    /// サブフォルダーの子行も同じ一覧に並ぶため、「親ディレクトリ == currentDirectory」で
    /// 判定すると子ファイルを選ぶたびにフォルダー移動が誤発火する(TASK-465)。
    /// 一覧がまだ届いていない起動直後のために、親ディレクトリの一致も同じ扱いにする
    /// (行が無いだけで、そこは既に表示中のフォルダーであり動かす必要がない)。
    func isReachableInCurrentListing(_ url: URL) -> Bool {
        if url.deletingLastPathComponent().normalizedPathKey
            == currentDirectory.normalizedPathKey { return true }
        return entry(forPathKey: url.normalizedPathKey) != nil
    }

    /// 一覧が一度でも反映されたか。ウィンドウは一覧を空で作って非同期に埋めるため、
    /// それまでの「行が無い」は「空のフォルダー」ではなく「まだ届いていない」を意味する。
    var hasLoadedEntries: Bool {
        listing.hasLoadedEntries
    }

    /// 選択中の行の ID(= URL)。Finder/CLI から開いたファイルの URL や
    /// restoreSelection のように、一覧を経由しない生の URL が入ってくる経路があるため、
    /// 書き込み時に native 裏打ちへ揃える。行との突き合わせで片側が NSString 裏打ちだと
    /// 比較のたびに Unicode 正規化が走る(344 件の実測で 1.93ms → 0.035ms)。
    ///
    /// **本文の提示はこの値から導かない**(ADR 0013)。選択はサイドバーの強調であって、
    /// 本文に何を出すかは窓の `PresentationIntent` が決める。
    var selection: FileListEntry.ID? {
        get { storedSelection }
        set {
            let normalized = newValue?.nativeBackedFileURL
            // 正規化キーは書き込み時に採る。一覧側(FileListEntry.pathKey)も構築時の
            // スナップショットであり、導出のたびに片側だけディスクを読み直すと、
            // 同じ入力から違う答えが出る(TASK-278)。
            storedSelectionPathKey = normalized?.normalizedPathKey
            storedSelection = normalized
        }
    }

    private var storedSelection: FileListEntry.ID? {
        didSet { scrollSelectionIntoView() }
    }

    /// `storedSelection` の `normalizedPathKey`。選択の書き込みと同時に更新する。
    @ObservationIgnored private var storedSelectionPathKey: String?

    // MARK: - 窓ごとの見せ方(兄弟型へ出してある)

    /// サイドバー表示 4 値のライブ値(ADR 0002「窓の状態」)。書き込み口は
    /// `SidebarDisplayState` の 2 メソッドだけ。詳しくは向こうの doc を参照。
    let display: SidebarDisplayState
    /// 絞り込みとスライドモード(窓ごと・永続化しない)。保存値の対がある表示 4 値とは
    /// 分けてある。詳しくは `SidebarTransientState` の doc を参照。
    let transient = SidebarTransientState()

    /// 相対パスコピー・Quick Open の基準ディレクトリ。ヘッダーのインジケータ表示に使う。
    /// git ルートの解決はリポジトリを開くディスク I/O を伴うため View の body では行わず、
    /// SidebarNavigator が一覧更新と同じ契機でメイン外から解決して書き込む。
    /// 解決前(初回表示直後)は nil でインジケータを出さない。
    var baseDirectory: BaseDirectoryDescriptor?
    /// 「変更のあるファイルのみ」を出してよいか。**メニューもヘッダーもこの値だけを見る。**
    ///
    /// 絞り込む git 状態が無いフォルダーでは、押せても何も起きない(TASK-537)。判定の実体は
    /// `BaseDirectoryDescriptor.allowsGitFeatures(_:)` にあり、差分表示側
    /// (`GitDiffAvailability`)も同じものを見るので、両者の条件がずれない。
    var canFilterChangedFiles: Bool {
        BaseDirectoryDescriptor.allowsGitFeatures(baseDirectory)
    }

    /// 「相対パスをコピー」で書き込む文字列。**規則の実装はここ 1 箇所だけ**にする
    /// (サイドバーと本文のパス参照メニューが同じ項目を持つため。TASK-422)。
    func relativePathForCopy(_ url: URL) -> String {
        PathRelativizer.relativePath(of: url, relativeTo: baseDirectory?.url ?? rootDirectory)
    }

    /// 表示中ディレクトリの git 状態。バッジも「変更のみ表示」の絞り込みもここだけを見る。
    ///
    /// nil は「リポジトリを解決できていない」= git 管理外・取得失敗・機能無効・まだ届いて
    /// いない、のいずれか。**空の値と nil を区別すること**が要点で、変更が 1 つも無い
    /// リポジトリは「空の SidebarGitStatus」であって nil ではない(TASK-285)。
    /// 取得は作業ツリー走査(ディスク I/O)を伴うため SidebarNavigator が一覧更新と同じ契機でメイン外から行う。
    /// 書き込みは `commit(_:)` だけを通す(同値なら書かない)。
    var gitStatus: SidebarGitStatus? {
        storedGitStatus
    }

    /// git 状態が変わったときに呼ばれる(TASK-637)。反映と昇格の両方を `commit(_:)` 1 箇所で拾う。
    /// 購読者は `SidebarTreePresenter` だけ。上書きは release でも precondition で止める(TASK-641 / 647)。
    @ObservationIgnored var onGitStatusChange: (() -> Void)? {
        willSet { precondition(onGitStatusChange == nil, "購読者は SidebarTreePresenter だけ。上書きすると展開が止まる") }
    }

    /// 反映の可否(発行順序 + ディレクトリ対付け)の判定だけを持つ調停器(ADR 0003)。
    ///
    /// **観測対象にしない。** 保留・発行順序の書き換えは画面に出ないため、観測させると
    /// 「保留しただけ」でも再描画とツールバー再同期が走る(TASK-278 と同型)。
    /// 画面に出る値は `gitStatus` だけで、そちらは観測対象のまま残す。
    @ObservationIgnored private var gitStatusGate = FileListGitStatusGate()

    /// `directory` の git 状態を反映する。可否の判定は `FileListGitStatusGate` が一括で行い、
    /// ここは結論を観測対象へ書くだけ。呼び出し元(SidebarNavigator)は sequence の採番だけを
    /// 担い、反映可否の判定には関与しない。
    ///
    /// - Returns: 受け付けた(反映または保留した)なら true。古い発行順序として無視したなら false。
    ///   呼び出し元はこれを見て `.git/index` 監視の張り直し可否を決める。
    @discardableResult
    func applyGitStatus(_ status: SidebarGitStatus?, for directory: URL, sequence: Int) -> Bool {
        let decision = gitStatusGate.accept(
            status,
            forDirectoryKey: directory.normalizedPathKey,
            sequence: sequence,
            entriesDirectoryKey: entriesDirectory.normalizedPathKey
        )
        switch decision {
        case .ignored: return false
        case .deferred: return true
        case let .apply(applied):
            var next = contents
            next.gitStatus = applied
            commit(next)
            return true
        }
    }

    /// `sequence` 以前に発行されたすべての取得結果を無効化する。ウィンドウを閉じるときに呼ぶ
    /// (TASK-300)。
    func invalidatePendingGitStatus(upTo sequence: Int) {
        gitStatusGate.invalidate(upTo: sequence)
    }

    /// サイドバーの NSTableView への操作(フォーカス要求・スクロール追従)。
    /// 参照の設定は SidebarTableViewLocator が行描画時に行う(SidebarTableFocuser)。
    @ObservationIgnored let tableFocuser = SidebarTableFocuser()

    /// 選択行を可視領域へ入れる。選択の書き込み点(storedSelection.didSet)だけを通すので、
    /// 矢印キー・クリック・フィルター・フォルダー再訪時の選択復元が同じ経路で追従する。
    ///
    /// 矢印キーは FileListView.handleKey が `.handled` で受け切っており、裏の NSTableView に
    /// 届かないため AppKit 標準の自動スクロール(選択移動に伴う scrollRowToVisible)は走らない。
    /// SwiftUI の List も、選択バインディングが外から書き換わっただけではスクロールしない(#414)。
    ///
    /// 行番号は `FileListSnapshot.index(of:)` で採る。キー操作側の移動判定と同じ関数を通すので、
    /// 「選択が隠れている」ときの扱いが 2 箇所に分かれない。
    private func scrollSelectionIntoView() {
        tableFocuser.scrollIntoView { [weak self] in
            guard let self, let selection = storedSelection else { return nil }
            return listSnapshot.index(of: selection)
        }
    }

    /// 表の選択行を `selection` へ戻す。テーブル発の選択の書き戻しを確定しなかったとき
    /// (`FileListView.tableSelection` / TASK-931)に呼ぶ。行番号は `scrollSelectionIntoView` と
    /// 同じく `FileListSnapshot.index(of:)` で採る。
    func restoreTableSelection() {
        tableFocuser.restoreSelection { [weak self] in
            guard let self, let selection = storedSelection else { return nil }
            return listSnapshot.index(of: selection)
        }
    }

    #if DEBUG
        /// `listSnapshot` の評価回数(テスト計測用の足場)。計数そのものは
        /// `SnapshotEvaluationCounter` が持つ。観測対象にすると読み出しが再描画を
        /// 呼ぶため `@ObservationIgnored`。
        @ObservationIgnored let snapshotEvaluations = SnapshotEvaluationCounter()
    #endif

    /// `directory` のフォルダー一覧(FolderListingView)へ渡す供給元。
    /// 判断の規則は `FolderListingSourceResolver` が持ち、ここは材料を渡すだけ。
    func listingSource(for directory: URL) -> FolderListingSource {
        FolderListingSourceResolver.resolve(
            for: directory,
            in: FolderListingSourceResolver.Listing(
                currentDirectory: currentDirectory,
                entriesDirectory: entriesDirectory,
                hasLoadedEntries: hasLoadedEntries,
                showChangedFilesOnly: display.showChangedFilesOnly,
                didFailListing: didFailListing
            ),
            filteredRows: { listSnapshot.filtered }
        )
    }

    /// いまの表示設定をまとめた絞り込み。プレビューのフォルダー一覧
    /// (FolderListingView)も同じ値を受け取り、同じ関数で適用する。表示設定は
    /// ここ 1 箇所に集約し、増えたときに片側だけ取り残されないようにする(TASK-288)。
    var listFilter: FileListFilter {
        FileListFilter(
            filterText: transient.filterText,
            gitStatus: display.showChangedFilesOnly ? gitStatus : nil,
            presentedPathKey: storedSelectionPathKey
        )
    }

    /// - Parameter display: この窓のサイドバー表示 4 値の初期値。本番のウィンドウ生成経路
    ///   (`SidebarNavigator.init`)は `SidebarDisplayDefaults.settings` を流し込む。
    ///   **既定値 `.initial` を残してあるのはテストのため**——本番の呼び出し元は
    ///   `SidebarNavigator.init` の 1 箇所きり(実測)で、そこは必ず保存値を渡す。
    ///   共有インスタンスの受け渡しではないので TASK-319 の形にはならない。
    init(
        currentDirectory: URL, entries: [FileListEntry], selection: FileListEntry.ID?,
        display: SidebarDisplaySettings = .initial
    ) {
        self.currentDirectory = currentDirectory
        rootDirectory = currentDirectory
        listing = Contents.Listing(entries: entries, directory: currentDirectory)
        let normalizedSelection = selection?.nativeBackedFileURL
        storedSelection = normalizedSelection
        storedSelectionPathKey = normalizedSelection?.normalizedPathKey
        self.display = SidebarDisplayState(settings: display)
        // init 中は commit を通らないので、派生する索引をここで揃える。
        entryIndex = FileListEntryIndex(entries: entries)
    }
}
