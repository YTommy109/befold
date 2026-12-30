---
id: TASK-975
title: ファイル削除の通知を待つ統合テストが、CI の混雑で時間切れになって落ちるのを直す
status: Done
assignee: []
created_date: '2026-12-29T15:28:37Z'
updated_date: '2026-12-30T03:14:18Z'
field_updated_at:
  status: '2026-12-30T03:14:18.359Z'
  content: '2026-12-30T03:14:18.359Z'
labels: []
dependencies: []
references:
  - docs/dev/flaky-test-filewatcher-investigation.md
  - https://github.com/YTommy109/befold/pull/873
priority: medium
type: bug
ordinal: 922000
workflow_history:
  - at: '2026-12-29T15:28:39Z'
    status: To Do
  - at: '2026-12-30T02:39:05Z'
    from: To Do
    status: In Progress
  - at: '2026-12-30T03:02:34Z'
    checked: {ac: [1, 2, 4]}
  - at: '2026-12-30T03:13:59Z'
    checked: {ac: [3]}
  - at: '2026-12-30T03:14:18Z'
    checked: {ac: [3]}
  - at: '2026-12-30T03:14:18Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 何が起きているか

`ViewerStoreIntegrationTests.deletingWatchedFileFiresOnFileGone` が、PR #873 の CI（run 52515059532 の初回、build-and-test (strict)）で落ちた。

- 失敗は `waitUntil が 60.0 seconds 以内に条件を満たさなかった` と、`firedCount → 0`（期待は 1）。テストの所要時間は 348 秒
- ファイルの書き換えは届いており、そのあとの削除の通知だけが時間内に観測されなかった
- PR #873 はファイル監視に触れていない

同じテストは過去にも落ちている。

- PR #171 の CI（監視の登録より先に削除していた。書き換えが届くのを待つ対策を入れた）
- TASK-116.6（CI の ThreadSanitizer）、TASK-933（手元の ThreadSanitizer 全件実行。345 秒で失敗し、CPU が別の処理と重なっていた）

## 再現の状況（実測 / 2026-12-29）

手元で `LIBDISPATCH_COOPERATIVE_POOL_STRICT=1` を付けても再現しなかった。関係する 3 スイートを 8 回、befoldTests 全件を 2 回（107 秒と 90 秒）実行し、すべて成功した。

## 原因の候補（どちらも未確認）

1. **通知が遅れただけ。** `onFileGone` は MainActor を経由して届くが、このテストは時間の上限を持つ `waitUntil` で待っている。`waitForMainActorDelivery`（`BefoldApp/BefoldTestSupport/Waiting.swift`）は、MainActor の混雑で予算を超える同じ形（TASK-335）のために作られ、上限をテストの `.timeLimit` に委ねる。このテストはまだ使っていない
2. **削除のイベントを取りこぼした。** この場合、待ち方を変えても直らない。製品側（FileWatcher / DocumentSource）の問題になりうる

待ち時間の上限を延ばすだけでは、混雑の度合いで再発する（TASK-335 の記録）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 失敗が「通知の遅れ」か「削除イベントの取りこぼし」かを、MainActor が混雑した状態を作るなどして見分け、根拠を Notes に記録している
- [x] #2 遅れと分かった場合、deletingWatchedFileFiresOnFileGone は MainActor の混雑だけでは落ちず、onFileGone を呼ばないように壊すと落ちる
- [x] #3 取りこぼしが起きるかを実測とコードで調べ、結果と断定できない範囲を Notes に記録している
- [x] #4 MainActor を経由して届く通知を時間の上限つきで待つ同じ形が ViewerStoreIntegrationTests と FileWatcherIntegrationTests に残っていないかを確かめ、残っていれば同じタスクで直している
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 切り分け（実測 / 2026-12-30）

結論: 手元で再現した失敗は「通知の遅れ」。監視の登録後、フォルダにほかの変更が無い条件では、削除イベントの取りこぼしは再現せず、コード上も経路が見つからなかった。

- 混雑の再現: MainActor を 100ms ずつ塞ぐタスクを 20 個並べ（1 巡約 2 秒）、BEFOLD_TEST_TIMEOUT_SECONDS=5、strict で実行。修正前の deletingWatchedFileFiresOnFileGone は、CI と同じ形（waitUntil の予算切れと firedCount 0）で落ちた
- 各段の時刻（削除からの経過）: 監視キューで検知 51ms → MainActor の onChange 2.1 秒 → 予算切れ 5.0 秒 → 猶予の開始 6.1 秒 → 猶予の終わり 6.4 秒 → onFileGone 8.4 秒。混雑なしでは 0.31 秒。MainActor の順番を 4 回待つ（onChange / 読み込みの着地 / 猶予タスクの開始 / 確定）
- 取りこぼし: 「書き換え → 着地 → 削除」を、strict と通常 × CPU 負荷あり・なしで各 1000 回、strict で MainActor を混雑させて 1000 回。計 5000 回で 0 件（監視の登録後、専用のフォルダ）
- コード: 削除後の通知で始まる読み込みは必ず不在を見る。古い読み込みの結果は世代の比較で捨てられ、watchdog を cancel できない。猶予は通知のたびに最初からになるが、フォルダにほかの変更が無ければ、残っている通知の分だけで止まる
- CI の 1 回（run 52515059532）: 待ち始めの 12:10:27 から 12:11:27 までに、テストが 1 件も終わらない空白が約 12・18・14 秒の 3 回ある。4 巡で 60 秒を超える見方に合う
- 言えないこと: CI のその 1 回で監視キューが削除を検知していたか（記録が無い）

## 修正

- 削除後の待ちは waitForMainActorDelivery。登録の確認は、監視キュー上で数えた通知と confirmWatcherArmed
- 登録の確認を waitForMainActorDelivery(action:) に替えるだけの案は採らない。0.5 秒ごとの書き込みが読み込みの世代を進め、結果が捨てられ続ける（実測: 30 秒の混雑で読み込み 57 回、着地 1 回）
- reflectsFileEditAfterDebounce も同じ形だったので、登録を確かめて 1 回だけ書き、上限なしで着地を待つ形にした
- FileWatcherIntegrationTests の待ち方は変更なし（冒頭の doc だけ直した）。detectsAtomicSave は対応済みで、ほかの上限つきの待機は監視キュー上の通知を待つもの（MainActor を経由しない）
- 呼び出し元が無くなった waitUntilWithRetryOnMainActor を削除

AC #3 は、もとは取りこぼしと分かった場合に製品を直す条件だった。その条件が成り立たなかったので、調べた結果と断定できない範囲を記録する条件に書き換えた。

現在の仕様（native-app-design.md とその先の文書）への反映は不要（テストだけの変更）。

## 担保

- 混雑の条件で、修正後は 3 回とも成功（約 19 秒）
- onFileGone を呼ばないようにすると deletingWatchedFileFiresOnFileGone が、監視の通知で読み込まないようにすると 2 件とも、.timeLimit（1 分）で落ちた
- 2 スイートを strict と通常で各 10 回、befoldTests 全件（2189 件）を各 1 回、すべて成功

## 範囲外で見つけたこと（未対応）

- 製品でも、書き込みの間隔が「読み込み + MainActor の 1 巡」より短い状態が続くと、書き込みが止まるまで表示が更新されない可能性がある（世代の追い越し。テストの混雑下でだけ実測）

次の 2 つはレビューで見つかった。TempDir は専用で、修正前のテストも登録を確かめてから削除していたので、今回の CI 失敗の原因とは考えにくい。

- 同じフォルダで別ファイルの作成・削除が続くと、onFileGone が止むまで届かない。Debouncer.schedule は最大待ち時間なしで置き直し、FileGoneWatchdog.schedule も猶予を最初からにする。レビュー係の実測（debounce 0.2 秒、FileWatcher 単体、削除後に別ファイルを約 5 秒作り続けた）: 0.1 秒間隔では最初の通知が削除の 5.16 秒後、0.5 秒間隔では通知が約 0.5 秒ごとに 10 回。猶予 1.0 秒が毎回張り直されるのはコードからの判断で、onFileGone までは動かしていない
- 監視の開始直後の削除は失われる（FileWatcher.startMonitorsAndCatchUp の doc にある既知の区間）。レビュー係の実測: 生成直後に削除すると 200 回中 151 回で通知 0 回（debounce 0.02 秒、0.1 秒待って判定）。製品で窓が残るのは、初回の読み込みが成功した後、登録より前に消えたときだけ。頻度は未確認

## 追加の確認（2026-12-30、f94750d0 のコード）

- 混雑の条件（MainActor を塞ぐタスク 20 個、予算 5 秒、strict）で 3 回とも成功（約 19 秒）
- ThreadSanitizer（予算 120 秒、並列幅 4）で 2 スイートだけを 5 回、すべて成功（各約 1 秒、データレースの警告 0 件）。過去に ThreadSanitizer で落ちたのは全件実行（TASK-933）なので、次の全件も回した
- ThreadSanitizer で befoldTests 全件を、CI の thread-sanitizer ジョブと同じ環境変数と test-watchdog の引数で 1 回: 2189 件すべて成功（100.9 秒、データレースの警告 0 件）。対象の 2 件は約 90 秒
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ファイル削除の通知を待つ統合テストが CI で落ちた件を調べ、手元の再現では MainActor の混雑による通知の遅れと分かった。監視キューは 51ms で検知するが、onFileGone まで MainActor の順番を 4 回待つため、待機の予算を超える。CI のその 1 回が同じだったかは、記録が無く断定できない。

ViewerStoreIntegrationTests の 2 件は、監視の登録を監視キュー上で確かめてから操作を 1 回だけ行い、壁時計の上限なしで結果を待つ形にした（上限は .timeLimit）。使われなくなった waitUntilWithRetryOnMainActor は削除した。製品コードは変えていない。
<!-- SECTION:FINAL_SUMMARY:END -->
