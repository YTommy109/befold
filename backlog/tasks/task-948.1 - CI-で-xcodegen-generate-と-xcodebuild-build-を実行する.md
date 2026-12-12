---
id: TASK-948.1
title: CI で xcodegen generate と xcodebuild build を実行する
status: To Do
assignee: []
created_date: '2026-12-12T01:32:23Z'
labels:
  - ci
  - design-audit
dependencies: []
parent_task_id: TASK-948
priority: high
type: chore
ordinal: 876000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
`.github/workflows/ci.yml` は `swift build` / `swift test` だけを実行し、xcodegen と xcodebuild は `release.yml` にしかない（2026-12-12 時点、ci.yml 内の出現 0 件）。QuickLook の appex、framework の同梱、`CGitShim` の `HEADER_SEARCH_PATHS` など Xcode 側にしか無い設定が組まれるのはリリースのときだけで、CLAUDE.md にも「swift build は通るが xcodebuild だけ落ちる」とある。定義の一本化（別サブタスク）より先に、安く壊れを検知できるようにする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 プルリクエストの CI で xcodegen generate と xcodebuild build（befold スキーム）が実行され、失敗すれば CI が落ちる
- [ ] #2 新規ファイルを追加して xcodegen generate を忘れた場合に CI が落ちることを確かめている
<!-- AC:END -->
