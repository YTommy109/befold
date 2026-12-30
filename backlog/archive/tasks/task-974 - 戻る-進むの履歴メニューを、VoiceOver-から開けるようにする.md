---
id: TASK-974
title: 戻る/進むの履歴メニューを、VoiceOver から開けるようにする
status: To Do
assignee: []
created_date: '2026-12-29T11:53:43Z'
updated_date: '2026-12-30T10:16:00Z'
field_updated_at:
  content: '2026-12-30T10:16:00.751Z'
labels: []
dependencies: []
references:
  - TASK-971
  - TASK-960
priority: low
type: enhancement
ordinal: 921000
workflow_history:
  - at: '2026-12-29T11:53:45Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
戻る/進むの履歴メニューは、長押し・右クリック・Cmd+クリックでだけ開く。VoiceOver から開く手段が見つからないため、履歴を選んで何段も移動する操作ができない。1 段ずつの移動は TASK-971 で直した。

裏付け:
- 実測（TASK-971、単体）: accessibilityPerformShowMenu() は false を返し、ボタンが持つアクセシビリティのアクションは AXPress だけだった。
- コード参照: BefoldApp/befold/Viewer/HistoryButtonView.swift の showMenu は、mouseDown と rightMouseDown からだけ呼ばれる。
- 未確認: 実際のアプリでの VoiceOver の動き。

サイドバーの行では、TASK-960 で支援技術からコンテキストメニューを開けるようにした。やり方の参考になる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 VoiceOver のメニューを開く操作（VO+Shift+M）で、戻る/進むの履歴メニューが開き、項目を選ぶとその位置へ移動する
- [ ] #2 履歴が無いときと、ボタンが無効のときは、メニューが開かない
- [ ] #3 クリック、長押し、右クリック、Cmd+クリックの動きが変わらない
- [ ] #4 支援技術からメニューを開く経路を外すと落ちるテストがある
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-30 利用者の決定: 見送ってアーカイブする。
- 理由: 現時点の利用者はほぼ作者だけで、作者は VoiceOver を使っていない。1 段ずつの戻る/進むは TASK-971 で VoiceOver からも押せるようにしてあり、代わりの手段がある
- 再開の条件: VoiceOver の利用者から要望が届いたとき
<!-- SECTION:NOTES:END -->
