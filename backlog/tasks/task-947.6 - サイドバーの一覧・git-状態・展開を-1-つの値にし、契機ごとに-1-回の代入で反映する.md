---
id: TASK-947.6
title: サイドバーの一覧・git 状態・展開を 1 つの値にし、契機ごとに 1 回の代入で反映する
status: To Do
assignee: []
created_date: '2026-12-13T12:30:59Z'
labels:
  - refactor
dependencies: []
parent_task_id: TASK-947
ordinal: 899000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
FileListModel を 7 つの協力型が書き換え、世代番号が 4 系統(git の sequence、一覧の generation、展開の generations/epoch、基準ディレクトリの generation)ある。一覧と git 状態はすでに 1 ターンで反映される経路があるが、展開は子リストの着地ごとに setEntries が走り、レビュー表示の自動展開は最低 2 回に分かれる。ディレクトリを表す値(currentDirectory / entriesDirectory / rootDirectory / snapshotRoot)のうち currentDirectory と rootDirectory は移動の意図なので値に入れない。ADR 0003 は判定が FileListGitStatusGate へ移った現状とずれている。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 一覧・git 状態・展開済みの行が 1 つの Equatable な値で表され、FileListModel への書き込み口はその値の代入 1 本になる
- [ ] #2 「1 回で反映」は契機(一覧の着地・git 状態の着地・子リストの着地)ごとに値まるごとを 1 回代入すること、と定義する。絞り込み OFF で一覧と git 状態を別々に出す経路(TASK-297)は残し、子リストを時間で待ってまとめることはしない
- [ ] #3 git 状態の反映判定は FileListGitStatusGate を通る 1 か所のまま(ADR 0003)で、ADR 0003 の記述を現状に合わせる
- [ ] #4 hasLoadedEntries の意味(TASK-530 / 650)、同じ値なら代入しない最適化(TASK-646)、選択の維持とスクロール要求の再試行が保たれる
<!-- AC:END -->
