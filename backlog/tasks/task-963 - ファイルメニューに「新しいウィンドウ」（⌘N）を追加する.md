---
id: TASK-963
title: ファイルメニューに「新しいウィンドウ」（⌘N）を追加する
status: To Do
assignee: []
created_date: '2026-12-24T11:36:41Z'
labels: []
dependencies: []
references:
  - BefoldApp/befold/App/DocumentlessWindows.swift
  - BefoldApp/befold/App/MainMenuBuilder.swift
documentation:
  - docs/dev/viewer-ui.md
priority: medium
type: feature
ordinal: 911000
workflow_history:
  - at: '2026-12-24T11:36:44Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ブックマークを新しいウィンドウで開きたい、という要望（2026-12-24）。今のメニューには新しいタブ（⌘T）しか無く、ブックマークは手前が空タブならその中、文書タブなら隣の新しいタブで開く。別の窓で見るには、タブで開いてからタブを窓の外へドラッグする必要がある。

空の窓を開く「新しいウィンドウ」があれば、⌘N のあとにブックマークを選ぶだけで済む。Quick Open・Open Recent・⌘O も、手前が文書の無い窓ならその中で開くので、同じ手順で使える。

現状（2026-12-24 にコードと docs/dev/viewer-ui.md で確認）:
- ⌘N はメニューで使われていない
- 文書の無い窓は DocumentlessWindows.open(relativeTo:) が開く。今は起点の窓があれば必ずそのタブになる。独立した窓にする口を足せばよく、新しい窓の型は要らない見込み
- 起点の窓が無い ⌘T は、すでに独立した空の窓を開いている（ホームを起点にサイドバーを畳む）

着手前に決めること: ブックマークのファイルが別の窓で既に開いているとき、今の規則（TASK-916）ではその窓が前面に出て、空の窓が残る。⌘N で開いた窓でも同じだと「新しいウィンドウで開く」目的を果たせない。規則を保つか、空の窓の中で開くようにするかを利用者に確認する。

範囲外: ブックマークの項目を修飾キーつきで選んで直接新しいウィンドウで開く操作。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 ファイルメニューに「新しいウィンドウ」（英語は New Window、⌘N）があり、窓が 1 つも無いときも、スライド窓が手前のときも使える
- [ ] #2 選ぶと、手前の窓のタブに入らず、独立した空の窓が前面に開く
- [ ] #3 手前の窓があるときのサイドバーの起点・開閉の引き継ぎを決め、viewer-ui.md に書いてある
- [ ] #4 開いた空の窓が手前のとき、どこにも開いていないブックマークを選ぶと、その窓の中で開く
- [ ] #5 別の窓で既に開いているブックマークを選んだときの動作が、着手前に決めたとおりになり、テストがある
- [ ] #6 ⌘T とタブバーの + の動作は変わらない
- [ ] #7 キーボードショートカットの一覧に ⌘N が載る
<!-- AC:END -->
