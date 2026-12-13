---
id: TASK-945.5
title: ファイル単位で保存するズームの値に件数の上限を付ける
status: To Do
assignee: []
created_date: '2026-12-13T04:05:01Z'
labels: []
dependencies:
  - TASK-945.1
parent_task_id: TASK-945
priority: low
type: task
ordinal: 893000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 5 段目。ZoomStore は ViewerZoomLevels に [正規化パス: Double] を上限も掃除も無く溜める(PathKeyedDictionary、利用者は ZoomStore だけ)。上限の件数と、古いものを消す基準は設計時に決める。メモリ上の PathKeyedTable(WindowPresentationMemory)も上限が無いが、窓の寿命で消えるので対象にするかは設計で判断する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 保存するズームの値に件数の上限があり、超えたら決めた基準で古いものから消える
- [ ] #2 上限を超えたときの挙動を確かめるテストがある
<!-- AC:END -->
