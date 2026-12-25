---
id: TASK-966
title: 係の Claude を Rex のタブで起動・終了する `/crew` スキルを追加する
status: Done
assignee: []
created_date: '2026-12-25T13:55:48Z'
updated_date: '2026-12-25T14:02:13Z'
field_updated_at:
  status: '2026-12-25T13:58:32.244Z'
  content: '2026-12-25T14:02:13.029Z'
labels: []
dependencies: []
priority: medium
type: chore
ordinal: 914000
workflow_history:
  - at: '2026-12-25T13:55:50Z'
    status: In Progress
  - at: '2026-12-25T13:58:32Z'
    from: In Progress
    status: Done
    checked: {ac: [1, 2, 3, 4, 5, 6, 7]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
常駐の担当エージェント 4 人（#854）は「指揮者のセッションが専用タブで起動して使う」と定義されているが、起動・状態確認・終了の手順がどこにも無く、毎回手作業になる。手作業では、同じ係を二重に起動する、常駐中の worktree を `/worktree-clean` が消す、といった事故を防げない。worktree の置き場は、Warp をやめたため `~/.warp/worktrees` ではなく、kura3d と同じ `.cache/worktrees/` とする（ユーザー決定、2026-12-25）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 `scripts/crew.sh up <係>` が、その係を Rex の別タブで `befold-<係>` の名前で起動し、指揮者と SendMessage で往復できる
- [x] #2 起動済みの係に up しても 2 人目は起動しない（自己テストで守る）
- [x] #3 implementer・reviewer・verifier は `.cache/worktrees/<係>` の専用 worktree で、investigator は指揮者の作業ツリーで動く
- [x] #4 down は待機中で未コミットの変更が無い係だけを終了し、worktree を残す（自己テストで守る）
- [x] #5 `worktree-clean.sh` が係の worktree を削除対象にしない（自己テストで守る）
- [x] #6 `.cache/` が git と dagayn の対象外になる
- [x] #7 リポジトリ内の worktree で main 側の CLAUDE.md が二重に読み込まれるかを実測し、二重なら除外する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
- 判定は `claude agents --json` の名前と状態で行う。対話セッションも載り、Rex のタブの一覧に頼らずに済む。一覧を取れないときは起動しない
- 実機: reviewer で起動、再 up で「起動済み」、SendMessage の往復、down でタブが閉じ worktree が残ることを確認。investigator は同じ起動コマンドで往復を確認。implementer と verifier は実機では未起動（worktree を使う経路は reviewer と同じ）
- CLAUDE.md の二重読み込み: 起きない（reviewer の起動時の文脈には worktree 側の 2 ファイルと利用者の設定だけ）。除外設定は足していない
- worktree-clean: 修正前は自己テストが「係の常駐 worktree が削除対象に入りました」で落ちた。除外後は通過。二重起動の判定を外した crew.sh でも自己テストが落ちる
- 未確認: verifier の画面収録と操作の権限、実作業中に許可待ちで止まらないか
- native-app-design.md への反映は不要（開発用の道具だけで、アプリの構成に変化なし）

方式の選択（2026-12-25、ユーザーと合意）:
- Claude デスクトップアプリではなく CLI を使う。係を Rex のタブに並べて動かすためで、デスクトップアプリのセッションは Rex のタブに置けない
- Claude Code のエージェントチームには乗り換えず、独立したセッションを Rex で動かして SendMessage でつなぐ。#854 の 4 人の係の定義をそのまま使え、係ごとに worktree を分けて常駐させられるため。エージェントチームの仕様は公式文書で確認していない
- 別のマシンで使うときは、`scripts/setup-git-hooks.sh` の実行と、個人設定（`~/.claude`）の適用が別に要る。係の auto モードは個人設定の既定値による
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
`scripts/crew.sh` と `/crew` スキルで、4 人の係を Rex のタブで起動・状態確認・終了できるようにした。二重起動、作業中や未コミットの係の終了、`/worktree-clean` による係の worktree の削除は、自己テストで守る。
<!-- SECTION:FINAL_SUMMARY:END -->
