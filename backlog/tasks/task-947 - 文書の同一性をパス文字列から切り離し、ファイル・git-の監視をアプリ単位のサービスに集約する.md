---
id: TASK-947
title: 文書の同一性をパス文字列から切り離し、ファイル・git の監視をアプリ単位のサービスに集約する
status: To Do
assignee: []
created_date: '2026-12-12T01:32:02Z'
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
- [ ] #1 窓の一覧がパスを鍵にした辞書ではなくなり、ファイル切替やリネームで鍵を付け替える処理が無くなる
- [ ] #2 リネーム時の移行が永続ストアだけで済み、窓の生存期間だけの記憶（スクロール位置・回転・履歴など）は移行を要しない
- [ ] #3 ファイルの読み込み・監視と、提示状態とその遷移規則が別の型に分かれる
- [ ] #4 同じリポジトリを複数の窓で開いても .git/index の監視とリポジトリのハンドルは 1 つで、窓は変更を購読する
- [ ] #5 サイドバーの一覧・git 状態・展開が 1 つのスナップショットとして 1 回で反映される
<!-- AC:END -->
