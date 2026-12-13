---
id: TASK-945.4
title: 廃止キーの削除とブックマークの移行を、スキーマ版数を持つ 1 本の移行表にする
status: To Do
assignee: []
created_date: '2026-12-13T04:04:58Z'
labels: []
dependencies:
  - TASK-945.1
parent_task_id: TASK-945
priority: low
type: task
ordinal: 892000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 4 段目。AppStores.retiredDisplayStateKeys(7 本)は起動のたびに削除し、BookmarkStore.migrateIfNeeded は init のたびに BookmarkedPaths の変換と hasManualOrder の付与を行う。スキーマ版数は無い。.claude/rules/userdefaults.md の規則(defer で removeObject、3 ケースのテスト)を移行表の上で満たす。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 移行は版数を持つ 1 本の表で行われ、済んだ版は再実行しない
- [ ] #2 廃止キー 7 本の削除とブックマークの移行が表へ移っている
- [ ] #3 旧値あり・なし・移行済みの 3 ケースのテストがある
<!-- AC:END -->
