---
id: TASK-948.1
title: CI で xcodegen generate と xcodebuild build を実行する
status: In Progress
assignee: []
created_date: '2026-12-12T01:32:23Z'
updated_date: '2026-12-12T11:16:49Z'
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
- [ ] #2 project.yml の設定の壊れ（swift build は通り xcodebuild だけが落ちるもの）で CI が落ちることを、使い捨てのコミットで確かめている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
AC#2 の書き換え: 起票時は「新規ファイルを追加して xcodegen generate を忘れた場合に CI が落ちる」だったが、befold.xcodeproj は .gitignore 済み（project.pbxproj を含む）で CI は毎回 xcodegen から作り直すため、この状況は CI では起こらない（手元だけの問題）。CI が新たに捕まえられるのは project.yml と Xcode 側の設定の壊れなので、それを確かめる条件に改めた。
実装: ci.yml に xcode-build ジョブ（macos-26 / Xcode 26.6 / brew install xcodegen → xcodegen generate → xcodebuild build -scheme befold）を追加。changes ジョブの判定に従い、BefoldApp を触らない push ではスキップする。署名は証明書を使わず Xcode の既定に任せる（手元の xcodebuild と同じ）。actionlint 通過。
手元の実測: project.yml の befold ターゲットで App/ZoomStore.swift を除外すると、swift build は成功、xcodebuild は exit 65（cannot find 'ZoomStore' in scope）。CI での確認は PR に使い捨てのコミットを積んで行う。
<!-- SECTION:NOTES:END -->
