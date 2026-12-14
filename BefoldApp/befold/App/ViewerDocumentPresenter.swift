import BefoldKit
import Foundation

/// **窓がその文書をどう提示しているか**——表示モード・倍率・スクロール位置——の遷移を受け持つ。
///
/// ADR 0002「文書の状態の規則」1 の実装点であり、次の 2 つの不変条件をここに閉じている。
///
/// 1. **保存値を読むのは提示開始の 3 契機だけ**（オープン・ファイル切替・モード切替）。
///    生きている窓が読み直すと、他窓の操作が後から効く。
/// 2. **表示中ファイル・表示モードを書き換える前に、退場側のスクロール位置を確定保存する**
///    （save-before-mutate）。後で保存すると入場側のキーへ誤って書かれる。
///
/// 1 の呼び出し元は `ViewerWindowPresentationEntryPointTests` がソース走査で個数を
/// 固定している（契機を増やす変更はテストが落ちる）。
///
/// ウィンドウ側への問い合わせはクロージャで受ける（`DocumentCommandController` と同じ形）。
/// プロトコルにすると、ウィンドウコントローラが兼ねる準拠がもう 1 つ増える。
@MainActor
final class ViewerDocumentPresenter {
    /// 表示状態の唯一の真実の源。
    private let store: ViewerStore
    /// ファイル毎の永続表示状態（倍率）。全ウィンドウ共有。
    private let zoomStore: ZoomStore
    /// この窓の生存期間だけのファイル単位の記憶（スクロール位置・表示モード）。
    /// **窓ごとに 1 個をここが所有する。** 値の置き場（文書の記録）は窓が持つ一覧を使う。
    /// 記憶そのものを外から注入しないのは、共有インスタンスを渡す経路をそもそも作らないため
    /// （`WindowPresentationMemory` の doc 参照）。
    /// 読み書きするのはこの型だけ。`private` にしていないのは、テストが記憶の中身を
    /// 観測するためだけの妥協（本番コードからここを触らないこと）。
    let presentationMemory: WindowPresentationMemory
    /// この窓で提示した文書の記録(TASK-947.2)。**窓ごとに 1 個をここが所有する**(外から
    /// 渡す口を持たない)。表示の記憶・⌘U の戻り先に加え、窓のリネーム追随と履歴
    /// (`SidebarNavigatorHost.recordCurrentDocument()`)もここから引く。
    let documents = WindowDocuments()
    /// スクロール位置の確定保存の実行先（JS ラウンドトリップを挟む）。
    private let documentCommands: DocumentCommandController
    /// 文書の読み込み。提示中のファイル(要求中の URL)は切替・リネームで変化するため都度参照する
    /// （窓と同じ 1 個）。
    private let source: DocumentSource
    /// そのモードをいま選べるか（ADR 0002 段 2 の導出はウィンドウ側に置いたまま引く）。
    private let canSelect: (ViewerDisplayMode) -> Bool
    /// ツールバーの再同期。
    private let refreshToolbar: () -> Void
    /// 表示モードが変わったときの差分の取り直し。
    private let refreshDiff: () -> Void
    /// サイドバーの git 状態の取り直し(比較基準の変更で新基準のバッジを取るため)。
    private let refreshGitStatuses: () -> Void

    /// cmd+U で離れた直前のモードと、その時のファイル。cmd+U はソース側（`.source` / `.diff`）と
    /// レンダリング側（`.rendered` / `.renderedDiff`）を往復するので、どちら側から離れても記憶し、
    /// 反対側へ戻るときに使う（差分を出していたなら差分へ戻る / TASK-483）。
    /// 保存値からは復元できない: 離脱側の cmd+U が保存値を上書きするため（TASK-370）。
    /// 記憶するのは `toggleSourceView()`、捨てるのは `setDisplayMode(_:)`（cmd+U 以外の
    /// モード指定はすべてそこを通る）。この 2 つに閉じる。
    /// ファイルはパスではなく文書の記録で覚える。リネームしても同じ文書として照合できる
    /// (パスで覚えていた頃はリネームで戻り先が失われた / TASK-947.2)。
    private var sourceToggleReturn: (document: DocumentRecord, mode: ViewerDisplayMode)?

    init(
        store: ViewerStore,
        zoomStore: ZoomStore,
        documentCommands: DocumentCommandController,
        source: DocumentSource,
        canSelect: @escaping (ViewerDisplayMode) -> Bool,
        refreshToolbar: @escaping () -> Void,
        refreshDiff: @escaping () -> Void,
        refreshGitStatuses: @escaping () -> Void
    ) {
        self.store = store
        self.zoomStore = zoomStore
        presentationMemory = WindowPresentationMemory(documents: documents)
        self.documentCommands = documentCommands
        self.source = source
        self.canSelect = canSelect
        self.refreshToolbar = refreshToolbar
        self.refreshDiff = refreshDiff
        self.refreshGitStatuses = refreshGitStatuses
    }

    /// url の文書を開く。窓内の記録を作り、その文書 ID を読み込みに渡す
    /// (描画は ID で同じ文書かを判定する / TASK-947.3)。文書を開く口はここだけ。
    ///
    /// 前のファイルの差分はここで捨てる。差分は表示中ファイルに紐づき、取得は非同期なので、
    /// 着地までの間に残っていると前のファイルの差分が新しいファイルの内容として描画される
    /// (開始時の無効化。着地時の確認は差分側にある / TASK-317)。読み込み側は提示状態に触らない。
    func openDocument(_ url: URL) {
        store.diffContent = .unavailable
        source.openFile(url, documentID: documents.recordCreating(for: url).documentID)
    }

    /// 表示中ファイル・表示モードを書き換える前に、退場側（現在の URL・現在のモード）の
    /// スクロール位置を明示的なキーで確定保存する。
    ///
    /// 切替後に保存すると、退場側の位置が入場側ファイル・入場側モードのキーへ誤って
    /// 保存されるため、必ず書き換え前に呼ぶこと。この save-before-mutate の順序制約を
    /// 負う入口はここだけで、呼び出し点はファイル切替（performFileSwitch）と
    /// モード切替（setDisplayMode）の 2 つ。
    ///
    /// 文書を持たずに開いた窓の最初の切替では、退場する文書が無いので何もしない。
    func saveScrollPositionBeforeTransition() {
        guard let url = source.requestedURL else { return }
        documentCommands.saveCurrentScrollPosition(
            for: documents.recordCreating(for: url), mode: ViewerBridge.ViewMode(isSourceMode: store.isSourceMode)
        )
        // 回転は面から同期で読めるので、位置と同じ契機・同じキーで記憶する
        // (通知を待たない分、押し出される心配が無い)。回転を持たない面は 0 を返す。
        presentationMemory.setRotation(documentCommands.currentRotation, for: url)
    }

    /// **窓がその文書を提示し始めるとき**に、ファイル単位の保存値・記憶をこの窓のライブ値へ読み込む。
    /// 呼んでよいのはオープン（init）とファイル切替（performFileSwitch）だけ
    /// （ADR 0002「文書の状態の規則」1）。生きている窓が再ロードのついでにここを通ると、
    /// 他窓が保存した倍率・位置を拾って勝手に動く（TASK-388）。リネームでも呼ばない
    /// （引き継ぐのは保存値ではなくライブ値。表示モードが同じ理由で読まない = TASK-369）。
    /// スクロール位置のキーは(パス, モード)粒度なので、表示モード確定後に呼ぶこと。
    /// 差分の取得もここで始める(本文の末尾のコメント / TASK-942)。
    func beginPresentingDocument(at url: URL) {
        store.zoom = zoomStore.zoom(for: url)
        store.scrollPositionToRestore = restoredScrollPosition(for: url, isSourceMode: store.isSourceMode)
        store.pdfRotation = presentationMemory.rotation(for: url)
        // 差分表示のままなら、差分の取得を提示開始と同じ同期区間で始める(TASK-942)。
        // 取得を始めた契機で差分は「未確定」になり、レンダラは着地まで前の表示を残す。
        // 読み込み完了 → git 状態の反映(gitContextDidChange)を待ってから取ると、その間は
        // openDocument が捨てた「差分なし」のまま描かれ、分割前のソースが一瞬見える。
        // 差分を出せない文書・差分オフでは refresh() のガードが何もせずに戻る。
        refreshDiff()
    }

    /// 退場側で発行したスクロール位置の保存が完了したときに、その位置をキーごと記憶し、
    /// キーがいま提示中の文書・モードと一致していればライブな復元値へも追いつかせる。
    ///
    /// **記憶は一致判定の前に行う。** ここへ届くのは退場側（いま提示中とは限らない文書）の
    /// 位置であり、一致したときだけ記憶する形にすると切替の退場側の位置が落ちる。
    ///
    /// 位置の取得は JS のラウンドトリップを挟むため、A→B→A のような素早い往復では
    /// 「A の保存が完了する前に A の提示開始（保存値の同期読み取り）が走る」順序が起きる。
    /// このとき復元値は A の古い位置のままで、遅れて完了した保存が拾い直されることもない
    /// （提示開始の契機は 3 つしかない = TASK-394）。
    ///
    /// **記憶から読み直さず、いま届いた値そのものを使うこと。** ここで反映するのは
    /// 自窓が発行した保存の結果に限られる。
    func applySavedScrollPositionToLiveValue(
        _ position: Double, for url: URL, mode: ViewerBridge.ViewMode
    ) {
        recordScrollPosition(position, for: url, mode: mode)
        guard url.normalizedPathKey == source.requestedURL?.normalizedPathKey else { return }
        guard mode == ViewerBridge.ViewMode(isSourceMode: store.isSourceMode) else { return }
        store.scrollPositionToRestore = position
    }

    /// 指定したファイル・モードの記憶済みスクロール位置。提示開始の 3 契機からだけ引く。
    private func restoredScrollPosition(for url: URL, isSourceMode: Bool) -> Double {
        presentationMemory.scrollPosition(
            for: url, mode: ViewerBridge.ViewMode(isSourceMode: isSourceMode)
        )
    }

    /// 面の中で完結した倍率変更(JS のズーム / PDF のピンチ・Ctrl+ホイール)を、
    /// **その倍率が属する文書**のキーで受ける。受け口をここ 1 箇所にするのは、
    /// 面ごとに「ライブ値をいつ更新するか」の規則が分かれると片方だけ直るため。
    ///
    /// ライブ値は「いまこの窓が出している文書」の倍率なので、出所が現在の文書と違う
    /// 遅延通知(切替直後に届いた切替前の文書の通知)では更新しない。保存だけを
    /// 出所のキーへ行う(TASK-391 と同じ作法)。
    func recordZoomChange(_ zoom: Double, for url: URL) {
        if url.normalizedPathKey == source.requestedURL?.normalizedPathKey {
            store.zoom = zoom
        }
        zoomStore.setZoom(zoom, for: url)
    }

    /// 面を 90 度単位で回し、回した結果(ファイル自身の向きに足した角度)をライブ値へ追随させる。
    /// 追随させないと、ファイルの変更で文書を作り直すたびに開いた時点の角度へ戻る(#742)。
    /// 結果は面から読み直す(自前で足すと、面が回さなかったときにずれる)。
    /// **記憶へは書かない。** 記憶へ届く経路は切替直前の pull 1 本
    /// (`saveScrollPositionBeforeTransition`)に限る。
    func rotate(byDegrees degrees: Int) {
        documentCommands.rotate(byDegrees: degrees)
        store.pdfRotation = documentCommands.currentRotation
    }

    /// 描画側から上がってきたスクロール位置を、その位置が属する文書・モードのキーへ記録する。
    /// 通知は遅れて届きうるので、キーは現在の提示対象ではなく通知が載せてきたものを使う
    /// （`ViewerWindowController+Renderer` の doc / TASK-400）。
    func recordScrollPosition(_ position: Double, for url: URL, mode: ViewerBridge.ViewMode) {
        presentationMemory.setScrollPosition(position, for: url, mode: mode)
    }

    /// いま表示中のモードを、その種別で成立するモードまで降格して返す。
    /// リネーム追随（`+FileNavigation.handleRename`）が引く。
    func supportedDisplayMode(_ mode: ViewerDisplayMode, for url: URL) -> ViewerDisplayMode {
        mode.supported(for: url)
    }

    /// 記憶済みの表示モードを降格して返す。ファイル切替（`+FileNavigation`）が引く。
    func restoredDisplayMode(for url: URL) -> ViewerDisplayMode {
        presentationMemory.restoredDisplayMode(for: url)
    }

    /// ⌘1 / ⌘2 / ツールバーの [レンダリング|ソース]。差分の有無を保ったまま表示の側を選ぶ
    /// (行き先の規則は `ViewerDisplayMode.switchingSide(toSource:canSelect:)` / TASK-934)。
    func selectSide(toSource: Bool) {
        setDisplayMode(store.effectiveDisplayMode.switchingSide(toSource: toSource, canSelect: canSelect))
    }

    /// ⌘3 / ツールバーの差分ボタン。いまの側のまま差分をオン・オフする
    /// (行き先の規則は `ViewerDisplayMode.togglingDiff(canSelect:)` / TASK-934)。
    /// 窓の差分の有無(`WindowPresentationMemory.showsDiff`)を書くのは、ここと CLI の表示指定
    /// (`applyCLIDisplay`)だけ(TASK-941)。
    func toggleDiff() {
        guard let target = store.effectiveDisplayMode.togglingDiff(canSelect: canSelect) else { return }
        setDisplayMode(target)
        presentationMemory.showsDiff = store.displayMode.showsDiff
    }

    /// 表示モードを変更し、store・この窓の記憶・ツールバーの表示更新までを一貫して行う。
    /// ⌘1〜⌘3・⌘U・ツールバー・オーバーフローメニューはすべてここを通る。
    /// 表示モードを変える入口はここだけ。
    func setDisplayMode(_ newValue: ViewerDisplayMode) {
        // validate を通らない経路（ツールバーのセグメント・オーバーフローメニュー）も
        // ここへ来るため、能力の確認は実行側にも置く（ADR 0002）。
        guard let url = source.requestedURL, canSelect(newValue) else { return }
        // 比較対象は記憶値（displayMode）ではなく、いま実際に出しているモード
        // （effectiveDisplayMode）。プレビューを持たない種別（.code）は保存値が .rendered の
        // ままソースを出しているため、保存値と比べると「選択済みの source セグメント」への
        // クリック・⌘2 が遷移扱いになる。スクロール位置を
        // rendered キーへ退避したまま空の source キーから復元するので先頭へ飛び、
        // 意味の無い .source が記憶される（TASK-368）。
        guard newValue != store.effectiveDisplayMode else { return }
        // モードを指定し直した時点で、cmd+U の戻り先の記憶は役目を終える。残しておくと
        // 「diff → cmd+U → cmd+2(source) → cmd+U → cmd+U」で diff へ戻ってしまう。
        // cmd+U 自身もここを通るので、toggleSourceView は呼んだ後に記憶し直す。
        sourceToggleReturn = nil
        saveScrollPositionBeforeTransition()
        applyDisplayMode(newValue)
        // 提示開始（モード切替）。切替先モードのキーから復元位置を読む。ここも保存値を読んで
        // よい 3 契機のひとつ（ADR 0002「文書の状態の規則」1）。
        store.scrollPositionToRestore = restoredScrollPosition(for: url, isSourceMode: store.isSourceMode)
        presentationMemory.setSourceSide(store.displayMode.isSourceMode, for: url)
        // 差分を取れるかどうかは表示モードに依存する。レンダリング表示中の refreshDiff は
        // 差分を捨てるため、モードが変わった契機で取り直さないとソース表示へ切り替えても
        // 差分が出ない（TASK-337）。applyDisplayMode ではなくここに置くのは、モードだけが
        // 変わる呼び出し元が setDisplayMode だけだから（performFileSwitch は URL 更新前に
        // 呼ぶため、そちらへ置くと切替前ファイルに対して git を起こす）。
        refreshDiff()
        // 他ウィンドウへは通知しない（理由は ViewerWindowControllerDelegate の doc / TASK-388）。
    }

    /// 表示モードを変更し、store への反映とツールバーの表示更新までを一貫して行う。
    /// 永続化を伴わない復元（init・performFileSwitch・handleRename）は
    /// 保存値を書き換えないためこちらを使う。
    /// store.displayMode の変更が SwiftUI の更新サイクルをトリガーし、
    /// ViewerWebView.updateNSView → updateContent が呼ばれ、
    /// 自動的にモード切替（必要なら再描画）が行われる。
    ///
    /// 差分表示から離れるときは、取得済みの差分本文をここで捨てる。着地時の確認
    /// （refreshDiff の URL・モード一致）だけでは、遅れて届く結果とは別に
    /// 「既に store に載っている古い本文」が次に差分へ戻った瞬間に一瞬見える。
    func applyDisplayMode(_ newValue: ViewerDisplayMode) {
        if store.displayMode != newValue {
            store.displayMode = newValue
            if !newValue.showsDiff {
                store.diffContent = .unavailable
            }
        }
        refreshToolbar()
    }

    /// 差分の比較基準を変える**唯一の入口**(TASK-353.2)。
    ///
    /// やることは「store へ書く」「旧基準の差分を `.pending` に落とす」「サイドバーの git 状態を
    /// 新基準で取り直す」の 3 つだけ。再描画・差分の取り直し・ツールバーの再同期は、取り直した
    /// 状態の反映(`SidebarNavigatorHost.gitContextDidChange`)が既存の経路で運ぶ。
    /// 差分を `.pending` に落とすのは、確定差分を表示中は降格しない既存規則(TASK-407)が
    /// 「基準が変わったのに旧基準の差分が新しいラベルの下に出る」ことを許してしまうため。
    func setComparisonTarget(_ target: GitComparisonTarget) {
        guard store.comparisonTarget != target else { return }
        store.comparisonTarget = target
        if store.showsDiff { store.diffContent = .pending }
        refreshGitStatuses()
    }

    /// CLI の `--source` / `--preview` / `--diff` / `--compare` を適用する。オープン時（init）と、
    /// 既に開いているウィンドウを指定して開き直したときの両方がここを通る唯一の入口。
    ///
    /// 表示の側の保存値は書き換えない（この起動限りの上書き。ADR 0002「保存値の書き込み規則」）。
    /// 差分の有無だけは窓の値として書く（TASK-941）。
    /// その種別で成立しないモードは降格規則へ通す。降格を挟まないと、ソース表示を持たない
    /// 画像・PDF に `--source` を渡したときだけ規則の外側に出る。
    /// 比較基準を先に決めるのは、`--diff` の差分取得が最初から指定の基準を読むようにするため。
    ///
    /// 行の指定(`--line`)は要求として store に置くだけで、スクロールは描画面側が満たす。
    /// モードを降格した結果ソース表示にならない種別(画像・PDF)では JS が要求を捨てる。
    ///
    /// 文書を持たない窓に当てるのは比較基準だけ(表示モードも行も文書の状態)。
    func applyCLIDisplay(_ overrides: CLIDisplayOverrides) {
        // 比較基準はサイドバーの git 状態にも効くので、文書の無い窓(フォルダーの一覧)にも当てる。
        if let target = overrides.comparisonTarget { setComparisonTarget(target) }
        guard let url = source.requestedURL else { return }
        if let mode = overrides.mode {
            // 差分の有無は窓の値として書く(`--diff` で開いてファイルを渡り歩けるように /
            // TASK-941)。降格前の指定で書くので、差分を描けない種別を `--diff` で開いても残る。
            // 表示の側はこの起動限りの上書きなので、記憶へは書かない。
            presentationMemory.showsDiff = mode.showsDiff
            applyDisplayMode(mode.supported(for: url))
        }
        if let line = overrides.line {
            store.revealLineRequest = LineRevealRequest(
                serial: (store.revealLineRequest?.serial ?? 0) + 1,
                documentID: documents.recordCreating(for: url).documentID, line: line
            )
        }
    }

    /// 記憶済みのソース表示モードを復元する（記憶は書き換えない）。
    func applyRestoredDisplayMode(for url: URL) {
        applyDisplayMode(presentationMemory.restoredDisplayMode(for: url))
    }

    /// cmd+U のソース表示トグル。レンダリング表示とソース表示を往復する。
    /// ⌘1 / ⌘2 の「指定」に対し、こちらは「往復」で動作が違う。
    /// 記憶（sourceToggleReturn）と消費がこのメソッドに閉じるため、
    /// 他の入口（⌘1〜⌘3・ツールバー）は関与しない。
    func toggleSourceView() {
        guard let url = source.requestedURL else { return }
        let leaving = (document: documents.recordCreating(for: url), mode: store.effectiveDisplayMode)
        let target = sourceToggleTarget
        setDisplayMode(target)
        // 実際に移れたときだけ、離れたモードを戻り先として覚える。
        if store.effectiveDisplayMode == target { sourceToggleReturn = leaving }
    }

    /// cmd+U の行き先。いまソース側ならレンダリング側、レンダリング側ならソース側。
    /// 直前に cmd+U で反対側から離れた同じファイルならそのモード（差分なら差分）、
    /// それ以外・選べなくなっている場合は ⌘1 / ⌘2 と同じ規則（差分の有無を保つ / TASK-934）。
    /// 記憶を残すのは、片側でしか差分を描けない種別（Mermaid など）で
    /// 「差分 → cmd+U → cmd+U」が差分へ戻れるようにするため（規則だけだと往路で差分が外れる）。
    var sourceToggleTarget: ViewerDisplayMode {
        let toSource = !store.isSourceMode
        return rememberedToggleTarget(toSource: toSource)
            ?? store.effectiveDisplayMode.switchingSide(toSource: toSource, canSelect: canSelect)
    }

    /// いま提示している文書の記録(無ければ nil)。⌘U の戻り先の照合に使う。
    private var currentRecord: DocumentRecord? {
        source.requestedURL.flatMap { documents.record(for: $0) }
    }

    /// cmd+U の戻り先の記憶のうち、いま使えるもの。別ファイル・同じ側・選べないモードは使わない。
    private func rememberedToggleTarget(toSource: Bool) -> ViewerDisplayMode? {
        guard let last = sourceToggleReturn, last.document === currentRecord else { return nil }
        guard last.mode.isSourceMode == toSource, canSelect(last.mode) else { return nil }
        return last.mode
    }
}
