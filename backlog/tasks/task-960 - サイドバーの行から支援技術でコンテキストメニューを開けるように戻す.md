---
id: TASK-960
title: サイドバーの行から支援技術でコンテキストメニューを開けるように戻す
status: To Do
assignee: []
created_date: '2026-12-22 00:00'
labels: []
dependencies: []
priority: medium
type: bug
ordinal: 908000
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
- [ ] #1 選択していない行（ファイルとフォルダー）の要素への AXShowMenu で、その行のメニューが開く
- [ ] #2 マウスの右クリックで出る項目が、ファイル・フォルダー・選択中の行・空白部分のどれでも変わらない
- [ ] #3 一覧を開いただけではメニューの中身（リモートリンクの解決）が評価されない
- [ ] #4 VoiceOver で選択していない行のメニューを開けることを実機で確かめ、結果を Notes に記録する
<!-- AC:END -->
