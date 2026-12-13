---
id: TASK-947.3
title: WebView からのスクロール・倍率の通知の保存先を、パスではなく文書 ID で表す
status: To Do
assignee: []
created_date: '2026-12-13T12:30:52Z'
labels:
  - refactor
dependencies:
  - TASK-947.2
parent_task_id: TASK-947
ordinal: 896000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-393 で、スクロール保存キーを実 DOM と一致させるため JS が通知にパス(docPath)を載せる形にした。そのためリネーム時に ViewerRenderer.handleRename(描画済みミラーの filePath)と JS の _mmdRenameDocPath で付け替えが要り(TASK-401)、AC#2 の「窓の生存期間だけの記憶は移行を要しない」を満たさない。描画ごとの文書 ID を JS に渡して通知で返させれば、Swift 側で文書の記録へ引ける。TASK-393 / 401 の不具合(遷移窓での誤保存、リネーム後の位置の巻き戻り)を再発させないこと。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 JS からの位置・倍率の通知は文書 ID を載せ、Swift はそれを窓内の文書の記録へ引いて保存先を決める
- [ ] #2 noteRename / _mmdRenameDocPath / renameDocPath によるリネーム時の付け替えが無くなる
- [ ] #3 TASK-393 / 401 の回帰テスト(jest と Swift)が通り、リネーム後の再描画で位置が巻き戻らない
<!-- AC:END -->
