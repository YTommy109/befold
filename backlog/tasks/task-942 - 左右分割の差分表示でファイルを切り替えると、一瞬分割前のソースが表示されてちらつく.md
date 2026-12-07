---
id: TASK-942
title: 左右分割の差分表示でファイルを切り替えると、一瞬分割前のソースが表示されてちらつく
status: To Do
assignee: []
created_date: '2026-12-07T08:57:29Z'
labels: []
dependencies: []
priority: medium
type: bug
ordinal: 869000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
左右分割(side-by-side)の差分表示のままファイルを切り替えると、まず分割していないソースコードが一瞬描画され、その後に左右分割へ切り替わる。レビューでファイルを次々に移るとき、毎回ちらつきが目に入る。上下(インライン)の差分表示で同じ現象が起きるかは未確認。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 左右分割の差分表示でファイルを切り替えたとき、分割していないソース表示を経ずに左右分割の差分が表示される
- [ ] #2 差分を取得している間に何を表示するかの振る舞いが決まっていて、分割前のソースを描画しない
- [ ] #3 原因(描画の順序)を実測で特定した記録が Implementation Notes にあり、順序が戻ると落ちるテストがある(自動テストで押さえられない部分は手動確認の手順を残す)
<!-- AC:END -->
