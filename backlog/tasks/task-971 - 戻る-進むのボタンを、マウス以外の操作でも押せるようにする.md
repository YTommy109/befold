---
id: TASK-971
title: 戻る/進むのボタンを、マウス以外の操作でも押せるようにする
status: Done
assignee: []
created_date: '2026-12-28T13:12:56Z'
updated_date: '2026-12-29T11:21:40Z'
field_updated_at:
  status: '2026-12-29T11:21:40.865Z'
  content: '2026-12-29T11:21:40.865Z'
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
  - at: '2026-12-29T10:52:36Z'
    from: To Do
    status: In Progress
  - at: '2026-12-29T11:03:08Z'
    checked: {ac: [2, 3, 5, 6]}
  - at: '2026-12-29T11:21:40Z'
    from: In Progress
    status: Done
    checked: {ac: [1, 4]}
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
- [x] #1 実際のアプリで、キーボード（キーボードナビゲーションとスペースキー）から戻るを押したときの、修正前の動きを確かめ、Notes に記録している
- [x] #2 マウス以外で押したときに、クリックと同じく 1 段だけ移動する
- [x] #3 マウス以外で押したときも、クリックと同じショートカットの表示が 1 回だけ出る
- [x] #4 クリック、長押し、右クリック、Cmd/Ctrl+クリックの動きが変わらない
- [x] #5 無効なボタンはどの操作でも移動しない
- [x] #6 マウス以外の経路を外すと落ちるテストがある
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
結論: HistoryButtonView が自分を target、自分の @objc メソッドを action に持ち、そのメソッドだけが onClick を呼ぶ。mouseDown も同じ action を sendAction で送る。変えるプロダクトコードはこの 1 ファイルで、公開 API も状態も増やさない。

## 変える場所

1. `BefoldApp/befold/Viewer/HistoryButtonView.swift`
   - init で `target = self` と `action = #selector(primaryClicked(_:))` を設定する
   - `@objc private func primaryClicked(_:)` が `onClick?()` を呼ぶ
   - mouseDown の `onClick?()` を `sendAction(action, to: target)` に替える。`guard isEnabled` は残す(sendAction は無効でも届くため)
   - 長押し、右クリック、Cmd/Ctrl+クリックの分岐は触らない
   - 1 段の移動と表示は、今までどおり `ViewerToolbarController.historyButtonClicked(by:)` の 1 か所
2. テスト(下記)
3. `docs/dev/viewer-ui.md` の「戻る / 進むのボタンはマウスでだけ押せる」を消す

» メニューは、専用の action(goBackFromMenu / goForwardFromMenu)で既に移動するので触らない。

## テスト

- 回数(単体): onClick の数え上げで、performClick、accessibilityPerformPress、fixture.click のそれぞれが 1 回だけ届く。target/action を外すとどれも落ちる
- 届かない操作(単体): 長押し、右クリック、Cmd+クリック、Ctrl+クリック、ボタンの外で離す操作で 0 回。entries を空にすると showMenu() が popUp の前に戻るので止まらない。メニューが実際に開くことは実機で見る
- 無効(単体): 上の 8 つの押し方すべてで 0 回
- 配線(窓): 戻るは c から、進むは a から、performClick、AX の押下、クリックで押す。真ん中の b に着き、押す前のツールチップと同じ文言が出る

書き方の注意:
- 窓の fixture は a/b/c の真ん中にいる。そこから押すと、二重に移動しても端で止まって同じ結果になるので、端へ移してから押す
- 無効のテストを sendAction で押さない。無効でも action が届く
- accessibilityPerformPress() の戻り値を見ない。action が届いても false を返す
- mouseUp は ShortcutHintTestSupport の窓が返す形を使い、NSApp.postEvent で積まない

## 採らなかった案

- onClick をやめて target を ViewerToolbarController にし、» メニューと action を共用する: ほかのボタンとは揃うが、init、構成表、» メニューの action 名、既存テストまで変わる。直したい問題には要らない
- accessibilityPerformPress だけを上書きする: スペースキーと performClick が動かない
- performClick だけを上書きする: AX の押下が動かない

## 設計レビューの観点(該当する可能性があるもの)

- 判定: 有効かどうかは今までどおり isEnabled だけで決める
- 兄弟: ほかのツールバーのボタンは target/action を既に持つ。持たないのは戻る/進むだけ
- 順序: NSToolbarItem.action がボタンの action を返すようになる。自動検証で無効のボタンが有効に戻らないことは実測した
- 粒度、非同期、キャッシュ、高頻度の経路: 触らない
- 型の大きさ: HistoryButtonView は 117 行。増えるのは数行

## 実機で確かめる手順の案(動作確認係か利用者)

準備: 同じフォルダーの a.md、b.md、c.md、d.md をサイドバーで順に開き、⌘[ を 1 回押して c.md にする。戻るを 1 回押すと b.md になるのが正しい(a.md なら二重に移動している)。
「キーボードナビゲーション」(システム設定 > キーボード)と「フルキーボードアクセス」(アクセシビリティ > キーボード)は別の設定なので、どちらで試したかを記録し、終わったら元に戻す。

1. VoiceOver(⌘F5): VO カーソルを戻るへ移し、VO+スペース。修正前は動かない見込み、修正後は b.md になり、下部に「戻る」のショートカットの表示が 1 回出る
2. フルキーボードアクセス: Tab などで戻るへ移り、スペース。見込みは 1 と同じ
3. キーボードナビゲーションだけオン: Control+F5 でツールバーへ移り、戻るでスペース
4. 対照として、1〜3 と同じ操作をブックマークのボタンでもする。ブックマークも動かなければ、戻る/進むだけの問題ではない
5. 進むでも同じことをする。先頭まで戻り、戻るが無効のまま、どの操作でも動かないことを見る。履歴の端まで移動してボタンが無効になったとき、フォーカスがどこへ行くかも見る
6. クリックで 1 段だけ移動する。長押し、右クリック、Cmd/Ctrl+クリックで履歴メニューが開く
7. 窓を狭めて » メニューから戻るを選ぶ。移動し、表示は出ない

1〜4 は、修正前(ce363018。動作確認係が残す)と修正後の両方のビルドで、利用者が並べて確かめる。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 着手時の実測(単体、2026-12-29、一時的なテストは削除済み)

履歴ボタンを今のまま、または target/action だけ付けて比べた。

| 押し方 | 今のまま | target/action あり・有効 | target/action あり・無効 |
| --- | --- | --- | --- |
| performClick | 何も起きない | action が 1 回 | 0 回 |
| accessibilityPerformPress() | 何も起きない | action が 1 回(戻り値は false) | 0 回 |
| スペースキーの keyDown | 何も起きない | action が 1 回 | 0 回 |

- accessibilityPerformPress() は action が届いても false を返す。Description の「false を返した」は、動かない根拠にならない。動かないことは action の回数で確かめた
- スペースキーの値はレビュー係の実測(単体プログラム)。NSApp.keyWindow がボタンの窓を返すようにして、フォーカスを当てたボタンへ keyDown を送った。常設テストにはしない(共有の NSApp の差し替えが要り、performClick のテストと守る範囲が重なるため)
- ツールバー内のボタンは、戻る/進むもほかのボタンも acceptsFirstResponder が true、canBecomeKeyView が false。テスト環境ではキーボードナビゲーションがオフで、オンのときの値は測れていない
- target/action を付けても、NSToolbarItem の自動検証で無効のボタンが有効に戻ることはない
- » メニューの「戻る」の action を送ると b.md から a.md へ移動し、表示は出なかった
- 履歴メニューを VoiceOver から開く手段は見つからない。accessibilityPerformShowMenu() は false で、アクションの一覧は AXPress だけ(範囲外)
- 未確認: 履歴の端で » メニューの項目が有効に見えるか

## 実装(2026-12-29)

- target/action を選んだ理由: accessibilityPerformPress だけの上書きではスペースキーと performClick が、performClick だけの上書きでは AX の押下が動かない。target/action なら 3 つとも同じ所へ届く
- テストを先に書き、変更前は performClick と AX の押下だけが落ちた(HistoryButtonViewTests 2 件、ShortcutHintRoutingTests 8 件)
- 変更後に崩して確かめた: action を外すと 3 つの押し方がすべて落ちる。mouseDown で二重に送ると、単体と窓の両方のクリックのテストが落ちる。mouseDown の isEnabled の確認を外すと、無効のクリックのテストが落ちる
- 検査: befoldTests 2189 件が成功(test-watchdog.sh 経由、known issue 1 件)、swiftformat、swiftlint は main との差分なし、markdownlint 0 件、xcodebuild 成功。ほかの 3 ターゲットは CI に任せる
- docs/dev/viewer-ui.md から「戻る / 進むのボタンはマウスでだけ押せる」を消した。native-app-design.md は型の責務が変わらないので更新しない

## 実機の確認(2026-12-29、利用者が手で確認。修正前 ce363018、修正後 94b006e3)

| 操作 | 修正前 | 修正後 |
| --- | --- | --- |
| キーボードナビゲーションをオンにし、Control+F5 と Tab で「戻る」へ移ってスペースキー | 何も起きない | 1 段戻り、ショートカットの表示が出る |
| 同じ方法で「進む」 | 試していない | 1 段進み、表示が出る |
| 戻るのクリック(1 段戻る)、長押し・右クリック・Cmd+クリック(履歴メニューが開く) | 試していない | 期待どおり |
| 戻るの Control+クリック | ツールバーの表示切り替えのメニューが出る | 同じ(以前からの動き) |
| 履歴の端で戻るが無効になったあとの Tab | 試していない | 次のボタンへ移れた |

- VoiceOver は実機で未確認(利用者の判断)。確かめたのは単体の AX の押下だけ。実機での AX の自動操作は -25211 で拒否された
- AC 1 は、実機で確かめた範囲(キーボードナビゲーションとスペースキー)に合わせて改めた
- AC 4 の根拠: クリック、長押し、右クリック、Cmd+クリックは修正後に期待どおり。Control+クリックは修正前後で同じ。長押し以下の分岐のコードは変えていない
- Control+クリックで履歴メニューが開かないのは以前からの動き。HistoryButtonView の Control の分岐は残し、doc コメントだけを事実に合わせた。docs/dev に、開くと書いた記述は無い
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
戻る/進むのボタンを、マウス以外の操作でも押せるようにした。HistoryButtonView が自分を target にした action を持ち、クリックも同じ action を通す。1 段の移動とショートカットの表示は、今までどおり 1 か所で行う。

- 実機(利用者が確認): キーボードナビゲーションとスペースキーで、修正前は動かず、修正後は 1 段移動して表示が出る。クリックと履歴メニューの動きは期待どおり
- 単体: 8 つの押し方を有効と無効のそれぞれで数えるテストを足した。action を外す、または二重に送ると落ちる
- 未確認: VoiceOver は実機で確かめていない(単体の AX の押下だけ確認)
<!-- SECTION:FINAL_SUMMARY:END -->
