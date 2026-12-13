---
id: TASK-947.5
title: .git/index の監視をアプリで 1 つのハブにし、窓は購読する
status: To Do
assignee: []
created_date: '2026-12-13T12:30:57Z'
labels:
  - refactor
dependencies: []
parent_task_id: TASK-947
ordinal: 898000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
各窓の SidebarGitStatusCoordinator が自前の GitIndexWatch(FileWatcher)を持ち、同じリポジトリを N 窓で開くと .git/index の監視が N 本になる。窓ごとの通知は別々の Task で届くため、GitDiffLoader の「1 回の変更を全窓へ 1 ターンで配る」前提(TASK-321 / 346)も構造上は保証されていない。libgit2 の git_repository はスレッド間で共有できないので(GitLibrary の doc、TASK-462)、ハンドルの共有はしない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 同じ indexURL を複数の窓が購読しても、監視(ウォッチャの生成)は 1 つで、最後の購読が解除されたら止まる(テストがある)
- [ ] #2 監視の鍵は GitRepository.indexURL の結果(worktree ごとの index)で、linked worktree 同士の通知が混ざらない
- [ ] #3 ハブは 1 回の変更を購読者全員へ await を挟まず同じターンで配る(破ると落ちるテストか構造がある)
- [ ] #4 窓を閉じると購読が必ず解除され、閉じた後に古い結果で監視が張り直されない(TASK-300 の回帰テストが通る)
- [ ] #5 libgit2 のリポジトリは今どおり操作ごとに開き、AC#4 の「ハンドルは 1 つ」をこの意味に読み替えたことを親の Notes に残す
<!-- AC:END -->
