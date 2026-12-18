---
id: TASK-947.4
title: ViewerStore から読み込みと監視を別の型に分け、現在の URL の置き場を 1 つにする
status: Done
assignee: []
created_date: '2026-12-13T12:30:55Z'
updated_date: '2026-12-14T02:33:27Z'
labels:
  - refactor
dependencies:
  - TASK-947.3
parent_task_id: TASK-947
priority: medium
type: task
ordinal: 897000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ViewerStore に読み込み(pendingURL / loadTask / loadGeneration)、監視(fileWatcher / fileGoneWatchdog / コールバック)、提示状態(displayMode / zoom / scrollPositionToRestore ほか)が同居している。現在の URL は pendingURL・currentURL(pendingURL の転送)・contentState.filePath・CurrentDocumentRef.initialURL にある。contentState.filePath は「着地した URL」という別概念で、読み込み中に新旧がずれるのは仕様(中間状態を描かないため)。openFile が diffContent を捨てる処理は I/O 側が提示状態に触る唯一の箇所。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 読み込みと監視を持つ型と、提示状態を持つ ViewerStore が別の型になり、ViewerStore に読み込み・監視への転送口が残らない
- [x] #2 要求中の URL の保持先が 1 つになり、CurrentDocumentRef.initialURL が無くなる。着地した URL(contentState.filePath)とは名前と doc で区別される
- [x] #3 ファイル切替時に前のファイルの差分を捨てる処理が提示側に移り、前のファイルの差分が一瞬見えない(テストがある)
- [x] #4 要求中の URL の置き場を 1 つにしたあと、リネーム・ファイル切替の後に WindowDocuments の現在の記録の url と一致することをテストで固定する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針(2026-12-13):
1. 新しい型 DocumentSource(befold/Viewer/。@MainActor final class、Observable にしない)へ、ViewerStore の読み込み・監視を移す: 要求中の URL・文書 ID・種別、loadTask / loadGeneration、fileWatcher / makeWatcher / debounce、fileGoneWatchdog、fileReader / contentLoader / makeChunkedReader、コールバック 3 つ(onFileRenamed / onFileGone / onContentReloaded)、openFile / loadContent / loadMoreLines / fileExists / isExistingFile / close。ViewerStore+FileWatching / +Loading は DocumentSource+FileWatching / +Loading へ移す
2. 着地した内容(ViewerContentState)は DocumentSource が作って書き、ViewerStore は同じ実体を必須の init 引数で受けて読む(effectiveDisplayMode / showsCodeContent が着地した種別を読むため)。store.contentState の参照(本体 30・テスト 152)は変えない
3. 持ち主: CurrentDocumentRef を DocumentSource で置き換える(URL と描画が確定した種別を読む共有参照の役目がそのまま重なる)。窓の let currentDocument: CurrentDocumentRef が let source: DocumentSource になり、窓に stored property は増えない(ViewerWindowController は 974/975)。ViewerDocumentPresenter / DocumentCommandController は DocumentSource を受ける。CurrentDocumentRef と initialURL は型ごと消える
4. 要求中の URL の置き場は DocumentSource.requestedURL 1 つ(pendingURL / currentURL を畳む)。contentState.filePath は「着地した URL」として doc で区別する(名前は landedURL にするか実装時に判断)
5. initialURL: フォールバックを消して全テストを流し、着地前に URL を読む箇所を実測で洗う。必要なら要求を早める(新しい状態は足さない)
6. AC#3: 前のファイルの差分を捨てる処理を ViewerDocumentPresenter.openDocument へ移す(open の直前、切替の順序は変えない)。switchFile の直後(着地前)に diffContent が .unavailable であることを同期で確かめるテストを置き、捨てる行を消すと落ちることを実測。open の呼び手が openDocument だけであることをソース走査テストで固定
7. AC#4: documents.record(withID: source.requestedDocumentID)?.url が requestedURL と一致することを、リネーム(着地前・着地後)・切替・訪問済みパスへの上書きリネームの後で確かめる
8. 移動 → 名前替えの順。テストの ViewerStore 直接生成(約 15 か所)とフィクスチャを先に DocumentSource へ付け替え、ビルドを通してから名前を変える
9. 文書: .claude/CLAUDE.md と rules/swift.md の『FileWatcher → ViewerStore → ViewerRenderer』、native-app-design.md。xcodegen generate と check-doc-symbols

/review-design(2026-12-13):
1 判定の真実の源: 新しい述語は isRequestLanded(着地した URL == 要求中の URL)だけ。既存の DocumentSurfaceStack の着地判定(contentState.filePath == store.currentURL)をそのまま DocumentSource へ移すもので、中身の有無では決めない
2 不変条件: 世代番号(loadGeneration)による着地の確認、chunkSession の同一性確認は読み込み側ごと移るので変わらない。『contentState の書き手は読み込み側だけ』は、ViewerStore が contentState を init 引数で受けて読むだけにすることで保つ
3 消費経路(本体の呼び手を全列挙): store.currentURL(DocumentSurfaceStack の着地判定・CurrentDocumentRef)、loadMoreLines / loadContent(+Renderer)、openFile(openDocument)、close(+WindowDelegate)、onFileGone / onFileRenamed / onContentReloaded(Assembler の配線)、fileReader(ViewerWindowController の pathResolver)、fileExists(+FileNavigation)。すべて DocumentSource へ付け替える。DocumentSurfaceStack と ViewerContentView は source を受ける(rendererDiffState(store:source:layout:))
4 新しい状態の表示: 増えない(状態は移すだけ)
5 順序: openFile 内の順序(監視停止 → 差分破棄 → 要求の差し替え → 読み込み → 監視)のうち、差分破棄だけが openDocument へ出る。openDocument は破棄してから source.openFile を呼ぶので、着地より前に破棄される順序は変わらない。initialURL は実測で洗う
6 高頻度経路: isRequestLanded は SwiftUI の body で毎回読むが、URL の比較 1 回で、従来と同じ
7 測るもの: AC#3 のテストは switchFile の直後(着地前)に同期で diffContent と描画側の差分の状態を読む。修正(破棄)を消すと落ちることを確かめる
8 世代管理: 差分の開始時の無効化を openDocument が持ち、着地時の確認(isContentLanded / 差分側の世代)は変えない
9 粒度: DocumentSource は窓ごとに 1 個。ViewerStore と同じ ViewerContentState を共有することを、ViewerStore の init の必須引数(contentState:)と、controller.store.contentState === controller.source.contentState のテストで固定する。open の呼び手が ViewerDocumentPresenter.openDocument だけであることはソース走査テストで固定する
10 行数(実測): ViewerStore グループ 400 → 約 190 へ。DocumentSource グループは新設で約 230。ViewerWindowController は 974/975: currentDocument を source に置き換えるので stored property は増えない(init の store 注入引数に source を足す分は、CurrentDocumentRef の生成行と相殺)。ViewerDocumentPresenter 349: 差分破棄の数行が増える。プロトコル準拠は増えない。注入クロージャも増えない
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 実装:
- DocumentSource(befold/Viewer/DocumentSource*.swift。旧 ViewerStore+Loading / +FileWatching を git mv)へ読み込み・監視を移した。ViewerStore は提示状態だけ(400 → 106 行)。ViewerContentState は DocumentSource が作って書き、ViewerStore は init の必須引数 contentState: で同じ実体を受けて読む
- 要求中の URL の置き場は DocumentSource.requestedURL 1 つ(pendingURL / currentURL / CurrentDocumentRef.initialURL を畳み、CurrentDocumentRef は型ごと削除)。setRequest(_:documentID:) が URL・文書 ID・種別を同時に差し替える。着地した URL(contentState.filePath)とは doc で区別
- initialURL を消した影響を実測: 全テストが通った。組み立て中(open 前)に URL を読んでいたのは ViewerContentView の openingFileType だけで、makeSplitViewController に開く予定の URL から導いた種別を渡す形にした(サイドバーの一覧は非同期で、open の後に URL を読む)
- AC#3: 前のファイルの差分を捨てる処理を ViewerDocumentPresenter.openDocument(source.openFile の直前)へ移した。担保は既存の ViewerWindowControllerDiffPendingTests の 2 件: 捨てる行を消すと fetchesDiffForSwitchedFileWhileDiffIsOn(:220 diffContent != .diff("DIFF"))と keepsPendingFromSwitchUntilDiffLands(:251 stateAtLanding == .pending)が落ちることを実測。差分表示中は取得の再開で既存の差分を降格しないため、ここで捨てないと残る。レンダリング表示で測る自作テストは捨てる行を消しても通った(refresh が .unavailable を書く)ので削除した。開く口が 1 つであることは ViewerWindowPresentationEntryPointTests.openFileHasExactlyOneCallSite(source.openFile の呼び手は ViewerDocumentPresenter だけ)で固定
- AC#4: DocumentSourceRequestTests(着地前のリネーム・着地後のリネーム・切替・訪問済みパスへのリネーム)。リネームで文書 ID を nil にすると 4 件が落ちることを実測。contentState の共有は storeAndSourceShareContentState(store に別の ViewerContentState を渡すと落ちる)
- responsibility-reviewer: High 0。M1(ビューが Bool 1 つのために DocumentSource 全体を受ける)→ DocumentSurfaceStack / ViewerContentView は isRequestLanded: () -> Bool を受ける形にし、rendererDiffState(store:isContentLanded:layout:) へ戻した。L1 renderedFileType の転送口 → 削除し DocumentCommandController が contentState.fileType を読む。L2 hasDocument の名前 → hasRequest。L3 呼び手の無い isExistingFile → 削除。L4 テストのヘルパー makeStore → makeSource(スイート名 ViewerStore*Tests の改名は見送り。差分が大きく、中身は型名で判断できるため)
- 検証(実測): swift test --skip PDF 2083 件 passed(known issue 1)、--filter PDF 103 件、CLI 83 件、xcodebuild 成功、swiftlint ベースライン差分なし(新規 0。既存の openViewer の行数 53→52 のみ)、check-type-group-size OK(ViewerWindowController 974 / DocumentSource 326 / ViewerStore 106)
- 文書: native-app-design.md(ツリー・DocumentSource / ViewerStore / ViewerContentState の行・伝搬の説明)、development.md、viewer-ui.md、viewer-rendering-dataflow.md、text-loading-dataflow.md、.claude/CLAUDE.md。ADR と設計スナップショット中の ViewerStore.openFile 等の記述は当時の記録として触っていない
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ViewerStore から読み込みと監視を DocumentSource に分け、要求中の URL の置き場を DocumentSource.requestedURL 1 つにした(CurrentDocumentRef と initialURL を削除)。ViewerStore は提示状態だけを持ち、着地した表示状態は DocumentSource と同じ ViewerContentState を読む。前のファイルの差分を捨てる処理は ViewerDocumentPresenter.openDocument へ移し、開く口が 1 つであることと要求中の URL・文書の記録の一致をテストで固定した。
<!-- SECTION:FINAL_SUMMARY:END -->
