---
id: TASK-947.4
title: ViewerStore から読み込みと監視を別の型に分け、現在の URL の置き場を 1 つにする
status: To Do
assignee: []
created_date: '2026-12-13T12:30:55Z'
updated_date: '2026-12-13T12:50:08Z'
labels:
  - refactor
dependencies:
  - TASK-947.3
parent_task_id: TASK-947
ordinal: 897000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ViewerStore に読み込み(pendingURL / loadTask / loadGeneration)、監視(fileWatcher / fileGoneWatchdog / コールバック)、提示状態(displayMode / zoom / scrollPositionToRestore ほか)が同居している。現在の URL は pendingURL・currentURL(pendingURL の転送)・contentState.filePath・CurrentDocumentRef.initialURL にある。contentState.filePath は「着地した URL」という別概念で、読み込み中に新旧がずれるのは仕様(中間状態を描かないため)。openFile が diffContent を捨てる処理は I/O 側が提示状態に触る唯一の箇所。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 読み込みと監視を持つ型と、提示状態を持つ ViewerStore が別の型になり、ViewerStore に読み込み・監視への転送口が残らない
- [ ] #2 要求中の URL の保持先が 1 つになり、CurrentDocumentRef.initialURL が無くなる。着地した URL(contentState.filePath)とは名前と doc で区別される
- [ ] #3 ファイル切替時に前のファイルの差分を捨てる処理が提示側に移り、前のファイルの差分が一瞬見えない(テストがある)
- [ ] #4 要求中の URL の置き場を 1 つにしたあと、リネーム・ファイル切替の後に WindowDocuments の現在の記録の url と一致することをテストで固定する
<!-- AC:END -->
