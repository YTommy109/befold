---
id: TASK-971
title: 戻る/進むのボタンを、マウス以外の操作でも押せるようにする
status: To Do
assignee: []
created_date: '2026-12-28T13:12:56Z'
labels: []
dependencies: []
references:
  - TASK-970
priority: medium
type: bug
ordinal: 918000
workflow_history:
  - at: '2026-12-28T13:12:59Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ツールバーの戻る/進む（HistoryButtonView）は、1 段の移動を mouseDown の中だけで行い、NSButton の target/action を持たない。このため、VoiceOver やキーボードでボタンを押しても移動しない可能性が高い。

裏付け:
- コード参照: BefoldApp/befold/Viewer/HistoryButtonView.swift の mouseDown と onClick。
- 実測（TASK-970 の差分レビュー、単体）: performClick では何も起きず、accessibilityPerformPress() は false を返した。
- 未確認: 実際のアプリで VoiceOver やスペースキーから押したときの動き。着手時に最初に確かめる。

⌘[ / ⌘] などのメニュー操作は別の経路で、この問題の対象ではない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 実際のアプリで、VoiceOver とフルキーボードアクセスから戻る/進むを押したときの現状を確かめ、Notes に記録している
- [ ] #2 マウス以外で押したときに、クリックと同じく 1 段だけ移動する
- [ ] #3 マウス以外で押したときも、クリックと同じショートカットの表示が 1 回だけ出る
- [ ] #4 クリック、長押し、右クリック、Cmd/Ctrl+クリックの動きが変わらない
- [ ] #5 無効なボタンはどの操作でも移動しない
- [ ] #6 マウス以外の経路を外すと落ちるテストがある
<!-- AC:END -->
