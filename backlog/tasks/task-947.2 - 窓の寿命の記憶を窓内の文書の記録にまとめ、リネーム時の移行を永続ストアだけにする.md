---
id: TASK-947.2
title: 窓の寿命の記憶を窓内の文書の記録にまとめ、リネーム時の移行を永続ストアだけにする
status: To Do
assignee: []
created_date: '2026-12-13T12:30:50Z'
labels:
  - refactor
dependencies:
  - TASK-947.1
parent_task_id: TASK-947
ordinal: 895000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WindowPresentationMemory の PathKeyedTable 4 つ(スクロール位置 2・表示の側・回転)、NavigationHistory のエントリ、ViewerDocumentPresenter.sourceToggleReturn(⌘U の戻り先)が窓の寿命の値をパスで引くため、リネームのたびに migrate / renameOccurred で移している。sourceToggleReturn は移し忘れていてリネーム後に戻り先が失われる。inode を鍵にする案は、一時ファイルへ書いて差し替える保存で inode が変わるため採らない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 スクロール位置・表示の側・回転・⌘U の戻り先・履歴のエントリが、窓内の文書の記録(参照型)を通して引かれ、リネームでは現在の文書の記録の URL を 1 回書き換えるだけで済む
- [ ] #2 WindowPresentationMemory.migrate と NavigationHistory.renameOccurred が無くなる
- [ ] #3 リネーム後に ⌘U で元の表示へ戻れる(修正前に落ちるテストがある)
- [ ] #4 handleRename が窓の寿命の記憶に対して行う移行は、描画側(947.3 の対象)を除いて無い
<!-- AC:END -->
