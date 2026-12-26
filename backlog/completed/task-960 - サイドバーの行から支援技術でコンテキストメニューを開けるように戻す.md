---
id: TASK-960
title: サイドバーの行から支援技術でコンテキストメニューを開けるように戻す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-22T00:00:00Z'
updated_date: '2026-12-22T00:30:02Z'
field_updated_at:
  status: '2026-12-22T00:30:02.936Z'
  assignee: '2026-12-22T00:11:36.063Z'
  content: '2026-12-22T00:30:02.936Z'
labels: []
dependencies: []
priority: medium
type: bug
ordinal: 908000
workflow_history:
  - at: '2026-12-22T00:11:36Z'
    from: To Do
    status: In Progress
  - at: '2026-12-22T00:17:57Z'
    checked: {ac: [1, 2, 3]}
  - at: '2026-12-22T00:30:02Z'
    from: In Progress
    status: Done
    checked: {ac: [4]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
PR #849（424d1682）で右クリックメニューを行ごとの .contextMenu から一覧の .contextMenu(forSelectionType:) 1 つへ変えたところ、行の中の要素への AXShowMenu でメニューが開かなくなった。

実測（2026-12-22、Debug ビルドをアクセシビリティ API で操作して、変更前の 3043a191 と PR 取り込み後を比較）:
- 行の中の AXStaticText / AXImage への AXShowMenu: 変更前はその行のメニューが開く。変更後は操作の一覧から消え、実行しても何も開かない
- 一覧（AXOutline）への AXShowMenu: 前後とも選択中の行のメニューが開く
- マウスの右クリック（5 行と空白部分）: 前後で同じ。メニュー body の評価も前後とも開いたときの 1 回だけ

影響の見込み: 選択していない行のメニューを VoiceOver などから直接開けない。VoiceOver そのものでは未確認なので、着手時に VO+Shift+M で確かめる。
行ごとの .contextMenu に戻すと PR #849 が減らした行の生成コストも戻るので、戻す場合は並べ替えと絞り込み解除の時間を測って判断する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 選択していない行（ファイルとフォルダー）の要素への AXShowMenu で、その行のメニューが開く
- [x] #2 マウスの右クリックで出る項目が、ファイル・フォルダー・選択中の行・空白部分のどれでも変わらない
- [x] #3 一覧を開いただけではメニューの中身（リモートリンクの解決）が評価されない
- [x] #4 VoiceOver で選択していない行のメニューを開けることを実機で確かめ、結果を Notes に記録する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. 行に .accessibilityAction(.showMenu) を付け、SidebarTableFocuser から表へ右クリックのイベントを送って、一覧に 1 つのメニューをその行で開く。行ごとの .contextMenu には戻さない（PR #849 が減らした行の生成コストが戻るため）
2. 表へ送るイベントの位置が対象の行に入ることを単体テストで固定する
3. PR #849 のレビューで使ったアクセシビリティ API の検証を、変更前（3043a191）と比べて回す
4. この方法で要素の構造が変わる・メニューが開かない場合は、行ごとの .contextMenu に戻す案を時間を測って比べる
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装: 行に .accessibilityAction(.showMenu) を付け、SidebarTableFocuser.openContextMenu(row:) が表へ右クリックのイベントを渡して、一覧に 1 つのメニューをその行で開く。行ごとの .contextMenu には戻していない（PR #849 が減らした行の生成コストが戻るため）。アクセシビリティ操作を足したことによる行の生成コストの増分は測っていない。
検証（2026-12-22、Debug ビルドをアクセシビリティ API で操作）: 5 行（ファイルとフォルダー、未選択と選択中）の要素への AXShowMenu で押した行のメニューが開き、公開される操作の一覧は PR #849 の前と同じ形に戻った。マウスの右クリックの項目は 5 行と空白部分で変更前と同じ。メニューの body の評価は、一覧を開いただけでは 0 回、開くたびに 1 回（一時ログで確認）。
テスト: 可視範囲の判定を外す / 座標変換を外すと、SidebarTableFocuserContextMenuTests の 2 本がそれぞれ落ちることを確認。4 ターゲットの全テスト・整形が通過。
文書: docs/dev にサイドバーの行メニューやアクセシビリティ操作の記述は無く、更新不要。

VoiceOver での確認（2026-12-22、ユーザーが実機で実施）: 選択していない行での VO+Shift+M の手順（ファイル z.txt とフォルダー m）を案内し、「問題なさそう」との回答を得た。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
サイドバーの選択していない行から、支援技術でコンテキストメニューを開けるように戻した。行が「メニューを表示」の操作を受け、SidebarTableFocuser が表へ右クリックのイベントを渡して、一覧に 1 つのメニューをその行で開く。アクセシビリティ API と VoiceOver で確認し、マウスの右クリックの項目とメニューの評価回数は変わらない。送る位置と、見えていない行を無視することはテストで固定した。
<!-- SECTION:FINAL_SUMMARY:END -->
