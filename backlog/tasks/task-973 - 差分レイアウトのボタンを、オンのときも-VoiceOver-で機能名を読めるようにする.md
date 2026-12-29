---
id: TASK-973
title: 差分レイアウトのボタンを、オンのときも VoiceOver で機能名を読めるようにする
status: To Do
assignee: []
created_date: '2026-12-29T11:53:39Z'
labels: []
dependencies: []
references:
  - TASK-971
priority: medium
type: bug
ordinal: 920000
workflow_history:
  - at: '2026-12-29T11:53:43Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ツールバーの差分レイアウトのボタンは、オン（左右分割）のとき、VoiceOver で機能名が読まれない疑いがある。以前からの作りで、TASK-971 の差分レビューで見つかった。

裏付け:
- コード参照: ViewerToolbarController+State.swift の applyDiffLayoutState と、ToolbarSegmentControls.swift の selectedSymbolImage。オンの画像は説明が空で作られる。行番号・差分・ブックマークはコントロールに setAccessibilityLabel を付けているが、差分レイアウトだけ付けていない。
- 実測（同じ作りの単体プログラム。シンボルは仮のもの）: オンにすると、コントロールの名前は nil、中の区画の名前はシンボル名（Rectangle split two by one）になった。
- 未確認: 実際のアプリで VoiceOver がどの名前を読むか。着手時に最初に確かめる。

ほかの 3 つのボタンも、コントロールの名前は正しいが、中の区画の名前はシンボル名になる作りである。画像はシンボルごとに共有しているので、状態で変わる文言を画像に載せない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 実際のアプリで、差分レイアウト・行番号・差分・ブックマークのボタンをオンとオフにしたとき、VoiceOver が読む名前を確かめ、Notes に記録している
- [ ] #2 差分レイアウトのボタンは、オンでもオフでも機能名が読まれる
- [ ] #3 ほかの 3 つのボタンも、オンのときにシンボル名が機能名の代わりに読まれない
- [ ] #4 読み上げ名の設定を外すと落ちるテストがある
<!-- AC:END -->
