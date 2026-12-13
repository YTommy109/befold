---
id: TASK-945.2
title: 窓ごとのライブ値＋アプリ全体の保存値を 1 つの汎用型で表す
status: To Do
assignee: []
created_date: '2026-12-13T04:04:52Z'
updated_date: '2026-12-13T04:34:15Z'
labels: []
dependencies:
  - TASK-945.1
parent_task_id: TASK-945
priority: medium
type: task
ordinal: 890000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 2 段目。ADR 0002 の形を持つ 5 設定(サイドバー表示 4 値 = SidebarDisplayDefaults、見出しジャンプ = HeadingJumpLevelDefaults、行番号 = ShowLineNumbersSetting、サイドバーの開閉 = SidebarStateStore、窓の大きさ = WindowFrameStore)が別々の実装になっている。違い: 書き込み専用プロトコルで生きている窓の再読込を防ぐのは 2 つだけ / 行番号は変更のたびに書き、開閉と窓の大きさは利用者の操作時だけ書く / 窓の大きさは窓の種類ごとに保存値を持つ / タブの継承(SidebarInheritance.Seed)はサイドバー系だけ。これを 1 つの汎用型(保存値の読み出しは窓の生成時に 1 回、書き込みは記録口だけ)にまとめる。差分のオン・オフは保存値を持たない設計(TASK-941)なので対象外。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 5 設定がすべて同じ汎用型で表され、保存値の読み出しと記録の口が共通になっている
- [ ] #2 生きている窓が保存値を読み直さないことが型で保証されている(記録口は書き込み専用)
- [ ] #3 窓の種類ごとの保存値(窓の大きさ)とタブの継承を汎用型の上で表せている
- [ ] #4 ViewerWindowDependencies.settingsStorage を撤去し、行番号の出発点はほかの窓の設定と同じく汎用型のストアから受け取る（束に生の KeyValueStorage を置かない。TASK-945.1 の責務レビューからの申し送り）
<!-- AC:END -->
