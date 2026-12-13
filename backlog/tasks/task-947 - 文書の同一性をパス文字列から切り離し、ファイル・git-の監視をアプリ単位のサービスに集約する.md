---
id: TASK-947
title: 文書の同一性をパス文字列から切り離し、ファイル・git の監視をアプリ単位のサービスに集約する
status: Done
assignee: []
created_date: '2026-12-12T01:32:02Z'
updated_date: '2026-12-13T14:40:23Z'
labels:
  - refactor
  - design-audit
dependencies:
  - TASK-944
documentation:
  - docs/adr/0003-git-status-guard-in-file-list-model.md
  - docs/adr/0006-git-integration-via-libgit2.md
  - docs/dev/native-app-design.md
priority: medium
type: task
ordinal: 874000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で挙がった指摘。

文書の同一性をパス文字列が担っている:
- `normalizedPathKey` の出現が 107 箇所、うち直接比較が 27 箇所ある
- `ViewerWindowManager.controllers` がパスを鍵にした辞書なので、ファイル切替やリネームのたびに `ViewerWindowSessionSync.remapController` で鍵を付け替える。リネーム 1 回で `handleRename` から約 9 箇所（タイトル、`ZoomStore.migrateZoom`、`presentationMemory.migrate`、`documentCommands.noteRename`、`store.handleRename`、履歴、`SessionStore` / `RecentDocumentsStore` / `BookmarkStore`）へ移行を配っている

`ViewerStore` に、読み込み（`loadTask` / `loadGeneration`）、監視（`fileWatcher` / `fileGoneWatchdog`）、提示状態（`displayMode` / `zoom` / `scrollPositionToRestore` ほか）の 3 つの役割が同居している。「いまの URL」が `pendingURL`・`currentURL`・`contentState` 側・`CurrentDocumentRef.initialURL` の 4 か所にある。

監視と git の更新は窓ごとの仕組みの重ね合わせになっている:
- 窓ごとに `FileWatcher`、サイドバーのディレクトリ監視、`GitIndexWatch` を持つ。同じリポジトリを N 窓で開くと `.git/index` の監視も N 本になる
- `GitStatusStore`、`GitCommandFileIndex`、`GitDiffLoader`、`WorktreeCatalog` が、それぞれ別のキャッシュと並行制御を持つ。リポジトリは操作のたびに開き直す。`GitDiffLoader` には「契機のターンで同期に呼ぶ」という規約が要る（TASK-321 / TASK-346）

サイドバーは 1 つの `FileListModel` を 7 つの協力型（`SidebarTreePresenter` ほか）が書き換え、世代番号が 4 系統、ディレクトリを表す値も 4 つ（`currentDirectory` / `entriesDirectory` / `rootDirectory` / `snapshotRoot`）ある。

窓が 2 種類ある状態では窓の一覧を二重に作り直すことになるため、TASK-944 の後に行う。ADR 0003（反映判定のガードを `FileListModel` に一本化）はこの形でも保つ。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 窓の一覧がパスを鍵にした辞書ではなくなり、ファイル切替やリネームで鍵を付け替える処理が無くなる
- [x] #2 リネーム時の移行が永続ストアだけで済み、窓の生存期間だけの記憶（スクロール位置・回転・履歴など）は移行を要しない
- [x] #3 ファイルの読み込み・監視と、提示状態とその遷移規則が別の型に分かれる
- [x] #4 同じリポジトリを複数の窓で開いても .git/index の監視とリポジトリのハンドルは 1 つで、窓は変更を購読する
- [x] #5 サイドバーの一覧・git 状態・展開が 1 つのスナップショットとして 1 回で反映される
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 棚卸し(Explore 4 本)の要点と、説明からの訂正:
- git の 4 ストア(GitStatusStore / GitCommandFileIndex / GitDiffLoader / WorktreeCatalog)はすでにアプリで 1 個ずつ(ViewerWindowManager / AppStores が保持)。窓ごとに分かれているのは .git/index の監視(SidebarGitStatusCoordinator.gitIndexWatch)だけ
- サイドバーのディレクトリ監視は存在しない(契機は windowDidBecomeKey の refreshFileList のみ)。FileWatcher を作るのは ViewerStore と GitIndexWatch の 2 か所
- libgit2 の git_repository はスレッド間で共有できない(GitLibrary.withRepository の doc、open を他ファイルで禁じる swiftlint 規則、TASK-462)。AC#4 の「リポジトリのハンドルは 1 つ」は、Swift 側の論理的な登録(indexURL ごとの監視と購読者)を 1 つにし、libgit2 は操作ごとに開く、と読み替える(TASK-947.5 の AC に反映)
- normalizedPathKey の出現は本体 142 / BefoldKit 27 / RenderKit 2 / テスト 498
- ADR 0003 は FileListModel に appliedGitStatusSequence / pendingGitStatus があると書くが、判定は FileListGitStatusGate へ移っている(TASK-947.6 で ADR を直す)
- サイドバーの一覧と git 状態はすでに 1 ターンで反映される経路がある。分かれるのは展開(子リストの着地ごとに setEntries)
- 潜在不具合: ViewerDocumentPresenter.sourceToggleReturn(⌘U の戻り先)はパスで照合し、リネーム時に移していない
- 窓の寿命の記憶のうち JS 側 docPath と描画済みミラーの filePath は、スクロール・倍率の保存キーとして通知にパスを載せているため(TASK-393 / 401)リネームで付け替えている。AC#2 を満たすため、通知の鍵をパスから文書 ID へ替えるサブタスク(947.3)を立てる
分割: 947.1 窓の台帳(AC#1) → 947.2 窓内の文書の記録(AC#2 の Swift 側) → 947.3 JS 通知の鍵を文書 ID に(AC#2 の残り) → 947.4 読み込み・監視の型を ViewerStore から分ける(AC#3)。947.5 index 監視のハブ(AC#4)と 947.6 サイドバーのスナップショット(AC#5)は独立。1 サブタスク = 1 PR。

2026-12-13 TASK-947.5: AC#4 の『同じリポジトリを複数窓で開いても .git/index の監視は 1 つ、リポジトリのハンドルは 1 つ』のうち、ハンドルは『監視は 1 つ・libgit2 のリポジトリは今どおり操作ごとに開く』と読み替えた。git_repository はスレッド間で共有できない(GitLibrary の doc / TASK-462)ため、ハンドルを共有すると操作の直列化が新たに要る。共有するのは監視(GitIndexWatchHub)だけにした

2026-12-13 全サブタスク完了: 947.1(窓の配列化)・947.2(文書の記録と永続ストアだけの移行)・947.3(文書 ID での切替判定)・947.4(DocumentSource への読み込み・監視の分離)・947.5(.git/index 監視のハブ。リポジトリのハンドルは監視 1 つと読み替え、libgit2 は操作ごとに開く)・947.6(サイドバーの中身を 1 つの値・書き込み口 1 本に。『1 回で反映』は契機ごとに値まるごとを 1 回渡すことと定義)
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
文書の同一性をパス文字列から切り離し(窓の配列・文書の記録と ID)、読み込み・監視を DocumentSource へ、.git/index の監視をアプリ単位の GitIndexWatchHub へ集約した。サイドバーの一覧・git 状態・展開は 1 つの値として契機ごとに 1 回で反映する。詳細は 947.1〜947.6。
<!-- SECTION:FINAL_SUMMARY:END -->
