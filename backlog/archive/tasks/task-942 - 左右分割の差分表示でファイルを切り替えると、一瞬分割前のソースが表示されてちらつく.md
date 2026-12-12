---
id: TASK-942
title: 左右分割の差分表示でファイルを切り替えると、一瞬分割前のソースが表示されてちらつく
status: Done
assignee:
  - '@claude'
created_date: '2026-12-07T08:57:29Z'
updated_date: '2026-12-07T11:08:31Z'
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
- [x] #1 左右分割の差分表示でファイルを切り替えたとき、分割していないソース表示を経ずに左右分割の差分が表示される
- [x] #2 差分を取得している間に何を表示するかの振る舞いが決まっていて、分割前のソースを描画しない
- [x] #3 原因(描画の順序)を実測で特定した記録が Implementation Notes にあり、順序が戻ると落ちるテストがある(自動テストで押さえられない部分は手動確認の手順を残す)
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. 提示開始(ViewerDocumentPresenter.beginPresentingDocument。呼ぶのはオープンとファイル切替だけ)の最後で refreshDiff() を呼び、差分オンなら openFile と同じ同期区間で .pending を立てる。.pending には必ず取得タスクが付き(取得できなければ refresh() のガードが .unavailable にする)、読み込み完了の通知に頼らない(通知が出ない TASK-943 の経路でも解ける)。当初は performFileSwitch に置く案だったが、ViewerWindowController グループが恒久例外の上限 973 行を超えるため、提示開始の口へ置いた
2. ContentUpdatePlanner: 差分が未確定(pending)の間は、描画済みの表示があれば内容が変わる入力(ファイル切替・保存)でも見送る。空のミラーでは従来どおり描く(空白を出さない)
3. DocumentSurfaceStack.rendererDiffState: 差分モードで本文が現在の URL に着地していない間は .pending を返す(isContentLanded は必須引数)。切替時に取得を始めると、差分が本文より先に着地しうるため
4. テスト: planner の純関数・rendererDiffState・コントローラ(切替直後と本文着地の同期区間で pending)。修正を 1 つずつ戻して落ちることを確認
5. viewer-ui.md / native-app-design.md を更新
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
原因の実測(テストハーネス。main.swift → other.ts、ソース差分、左右分割。各時点の store の状態とレンダラへ渡る DiffState を記録した):
- switchFile の同期区間: openFile が diffContent を .unavailable に確定し、旧ファイルの本文 + DiffState.none になる
- 本文の着地(onContentReloaded の同期区間): 新ファイルの本文 + .unavailable(DiffState.none)
- その後 onContentReloaded → git 状態 → gitContextDidChange → refresh で pending → diff
planner がこの入力に .render を返すことは実測していない(コード参照: ContentUpdatePlanner.plan は pending でない入力をミラーとの比較だけで判定し、差分の有無が違えば .render)。したがって分割前の描画は旧ファイルと新ファイルで計 2 回起きうる。インラインで同じ中間描画が起きるかは測っていない(DiffState.none への遷移はレイアウトに依らないので、起きると推定)。

単純化の検討: 新しい状態は足さず、既存の ViewerDiffContent.pending(TASK-407)の意味を『描画済みの表示を残す』へ広げた。取得の開始を提示開始へ寄せたので、読み込み完了の通知に依存しなくなった。当初は performFileSwitch に置く案だったが、ViewerWindowController グループが恒久例外の上限 973 行を超えるため、提示開始(ViewerDocumentPresenter.beginPresentingDocument)へ置いた。TASK-330 の『差分とバッジの契機を束ねる』の例外になるので、gitContextDidChange と refreshDiff の doc に書いた。

修正を戻して落ちることを確認:
- 提示開始の取得を外す → 『差分表示のままファイルを切り替えると、差分の着地まで未確定のまま描画を見送る』が stateAtLanding == .pending で落ちる
- planner を戻す → 『未確定の間はファイルを切り替えた入力も見送る』『未確定の間は内容が変わった入力も見送る』が落ちる
- 着地判定を外す(純関数) → 『本文が現在のファイルに着地するまでは差分を未確定として渡す』の diff / unavailable の 4 ケースが落ちる
- 着地判定の配線を isContentLanded: true に固定 → 『切替先の差分が本文より先に着地しても、本文の着地までは未確定として渡す』が落ちる

検証: swift test --skip PDF 2050 件 / --filter PDF 103 件すべて成功。swiftlint は変更ファイルの警告 0 件。swiftformat --lint 差分なし。check-type-group-size.sh --check 成功。xcodebuild build 成功。

実機確認(2026-12-07。開発版の Debug ビルドに planner の判定を NSLog する一時ログを入れて測った。ログは削除済み。目視ではない): git リポジトリで a.swift・b.swift を変更し、⌘3 で差分、⌘\ で左右分割にして、⌘P で a ⇄ b を 7 回切り替えた。7 回とも『skip(旧ファイル、本文未着地) → skip(新ファイル、差分未着) → render(新ファイル、diff あり、sideBySide)』で、差分なしの描画は 0 回だった。変更のない c.swift へ切り替えると、skip 1 回のあと差分なしで描画した(未確定のまま固まらない)。

手動確認の手順(描画の見た目は自動テストで押さえられない): 変更のあるファイルが 2 つ以上ある git リポジトリでファイルを開き、⌘3 で差分、⌘\ で左右分割にする。⌘P またはサイドバーで別のファイルへ移り、分割前のソースが一瞬出ないことを見る。変更のないファイルへ移ったら、ソースが出ることも見る。

取得中の表示の決定(AC#2): 前のファイルの表示を残す。代償として、切替先の差分が届くまで、新しいタイトルの下に前のファイルが出る。残す時間は libgit2 の差分取得(GitDiffReader、パスを 1 ファイルに絞った呼び出し)の所要時間で、タイムアウトは無い。取得が返らなければ前のファイルが残り続ける。

残る制約:
- 切替時点の canSelect(.diff) は、git 状態を一覧から読み、isBinaryContent を旧ファイルの contentState から読む(ViewerCapabilitiesFactory.make)。git 状態がまだ取れていない切替(別のディレクトリへ Quick Open で移った直後など)や、画像・PDF から変更のあるコードへの切替では、取得を始めない。そのときは .unavailable のまま描くので、従来どおりの中間描画が残りうる
- 差分オンの切替では git の差分取得が 1 回から 2 回に増える(実測: RecordingDiffReader で切替 1 回あたり、修正前 1 回 → 修正後 2 回。どちらも切替先。提示開始と git 状態の反映の 2 契機)
- 着地判定は contentState.filePath == store.currentURL の == 比較。finishLoading に渡る URL は pendingURL から取った target そのもの(ViewerStore+Loading の loadContent → applyLoaded)なので一致する
- responsibility-reviewer は起動していない(型・プロトコル準拠・stored property・注入クロージャは増やしていない。増えたのは static func 1 つ)
- TASK-943(同内容の 2 ファイル間で完了通知が出ない)の差分取得の側は、提示開始で取得するようになったので解けている可能性がある(未検証)
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
差分表示のままファイルを切り替えたとき、分割前のソースが中間状態として描かれていた。原因は、openFile が差分を『差分なし』に確定させ、差分の取り直しが読み込み完了 → git 状態の反映を待っていたこと。提示開始で差分の取得を始めて未確定にし、レンダラは未確定の間、描画済みの表示を残す(取得中は前のファイルを出す)。本文が着地するまでは差分モードの状態を未確定として渡し、旧ファイルの本文に新ファイルの差分を重ねない。単体・コントローラのテストを追加し、修正を 1 つずつ戻すと落ちることを確認した。実機では判定のログで、7 回の切替すべてで差分なしの描画が 0 回だった(目視ではない)。残る制約: 切替先の git 状態が未取得の切替や、画像・PDF からの切替では中間描画が残りうる。差分オンの切替では git の差分取得が 1 回から 2 回に増える。取得にタイムアウトは無い。
<!-- SECTION:FINAL_SUMMARY:END -->
