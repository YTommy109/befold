---
id: TASK-973
title: 差分レイアウトのボタンを、オンのときも VoiceOver で機能名を読めるようにする
status: Done
assignee: []
created_date: '2026-12-29T11:53:39Z'
updated_date: '2026-12-30T10:26:42Z'
field_updated_at:
  status: '2026-12-30T10:26:42.604Z'
  content: '2026-12-30T10:26:42.604Z'
labels: []
dependencies: []
references:
  - TASK-971
priority: low
type: bug
ordinal: 920000
workflow_history:
  - at: '2026-12-29T11:53:43Z'
    status: To Do
  - at: '2026-12-30T10:20:24Z'
    from: To Do
    status: In Progress
  - at: '2026-12-30T10:26:42Z'
    from: In Progress
    status: Done
    checked: {ac: [1, 2]}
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
- [x] #1 差分レイアウトのボタンに、行番号・差分・ブックマークと同じ形で読み上げ名を付け、オンでもオフでも機能名になっている
- [x] #2 読み上げ名の設定を外すと落ちるテストがある
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-30 利用者の決定: 範囲を縮め、優先度を Low に下げた。単独では着手せず、ツールバーを次に触るときに一緒に直す。
- 外したもの: 実際のアプリで 4 つのボタンを VoiceOver で確かめることと、ほかの 3 つのボタンの中の区画がシンボル名になる件
- 理由: 現時点の利用者はほぼ作者だけで、作者は VoiceOver を使っていない。手間の大半が実機での確認にある
- VoiceOver の利用者から要望が届いたら、外した範囲も見直す

2026-12-30 実施: 利用者が番号を指定して着手を指示したため、縮小後の範囲で単独で実施した。
- 方針: 差分レイアウトだけに setAccessibilityLabel を足すのではなく、ToolbarSegmentControls.setToggleSegment の label を必須引数にし、読み上げ名の設定をそこへ集めた。オン・オフを持つ 4 つのボタンで付け忘れるとコンパイルが通らない
- 実測: 修正前は diffLayoutChangeUpdatesLayoutButton がオン・オフの両方の読み上げ名の検査で落ち、修正後は通る
- 検証: befoldTests 2208 件、befoldWebKitTests 9 件、befoldPDFTests 92 件、befoldCLITests 85 件が通過。xcodebuild 成功。swiftlint は origin/main との差分なし
- 未実施: 実際のアプリでの VoiceOver の確認（縮小時に範囲から外したもの）
- native-app-design.md への反映は不要（型や責務の構成に変化なし）
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
差分レイアウトのボタンに、オンでもオフでも機能名の読み上げ名が付くようにした。読み上げ名は setToggleSegment の必須引数にまとめ、付け忘れを防ぐ。
<!-- SECTION:FINAL_SUMMARY:END -->
