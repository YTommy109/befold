---
id: TASK-956
title: GitStatusStoreTests の合流テストが、2 本目の合流前に 1 本目を完了させてしまい TSan で落ちる
status: Done
assignee:
  - '@claude'
created_date: '2026-12-14T08:52:05Z'
updated_date: '2026-12-14T09:10:28Z'
labels:
  - ci
  - test
dependencies: []
priority: medium
type: bug
ordinal: 902000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
main の CI（run 49236320426、66733193 の push）の thread-sanitizer で GitStatusStoreTests.foldsConcurrentRequestsForSameRoot が reader.callCount == 2 で落ちた（期待は 1）。

原因（コード参照）: テストは 2 本目のルート解決のクロージャの中で secondRootResolved を開き、それを待って 1 本目の足止めを解く。ゲートはクロージャが値を返す前に開くので、2 本目がメインアクターへ戻って GitStatusStore.snapshot(forRepositoryAt:) で inFlight を確かめる処理は、その時点で予約されているとは限らない。1 本目が先に完了して inFlight を消すと、2 本目は git をもう一度呼ぶ。TSan の 5〜15 倍の遅さでこの順序が出る。テストの doc コメントにある「2 本目の復帰は既に enqueue されている」は成り立たない。

同じテストの CI 失敗は TASK-619（ゲート予算の超過）に続いて 2 回目なので、待ち時間の調整ではなく、2 本目が実際に合流したことを待つ形にする。doesNotFoldRequestsWithDifferentTargets も同じゲートを使っており、合流を誤って起こす回帰を空振りで通しうる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 foldsConcurrentRequestsForSameRoot は、2 本目が実行中の取得に合流したことを確かめてから 1 本目の足止めを解く（壁時計の上限を足さない）
- [x] #2 doesNotFoldRequestsWithDifferentTargets は、2 本目が git を呼んだことを確かめてから足止めを解く
- [x] #3 合流の処理を外すと foldsConcurrentRequestsForSameRoot が落ちることを実測する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. GitStatusStore に、実行中の取得へ合流したときに呼ぶ通知（init 引数、既定は何もしない）を足す
2. foldsConcurrentRequestsForSameRoot はその通知で開くゲートを待ってから足止めを解く
3. doesNotFoldRequestsWithDifferentTargets は reader の 2 回目の呼び出しで開くゲートを待ってから足止めを解く。合流の通知が来たら失敗として記録する
4. 合流の処理（inFlight の再利用）を外すと 1 のテストが落ちることを実測する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-14 実装
- GitStatusStore に didJoinInFlight（init 引数、既定は何もしない、@MainActor）を足し、snapshot(forRepositoryAt:) が inFlight へ合流した直後に呼ぶ。外から見える状態（ルート解決の完了）では 2 本目が inFlight を確かめる前に 1 本目が完了する順序を排除できないため、合流そのものを通知させた。壁時計の上限は足していない（ADR 0012）
- foldsConcurrentRequestsForSameRoot: 合流通知を待ってから足止めを解く。畳み込みが壊れたときは 2 回目の reader 呼び出しでも同じゲートを開け、止まらずに callCount で落ちるようにした（通知だけを待つ版は、合流処理を外すと 10 分以上止まった）
- doesNotFoldRequestsWithDifferentTargets: reader の 2 回目の呼び出しを待ってから足止めを解く。合流通知が来たら Issue を記録し、待ちも解く
- 実測: 合流処理を外すと foldsConcurrent が callCount == 1 の不一致で 0.002 秒で落ちる。キーから基準を外すと doesNotFold が合流の Issue と callCount == 2 の不一致で落ちる。修正後は通常 30 回・TSan（swift test --sanitize=thread）10 回とも全通過
- main の TSan（run 49236320426）は 3 回目の再実行で通過（2 回目はランナー確保の失敗で未実行）。今回の失敗は 1 回だけで、上の順序の競合と合う
- native-app-design.md への反映は不要（テストのための通知口を足しただけで、公開構成に変化なし）
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
GitStatusStore の合流テストが、2 本目の合流前に 1 本目を完了させうる順序で TSan で落ちた。ストアに合流の通知口（didJoinInFlight）を足し、テストは合流そのもの（または 2 回目の git 呼び出し）を待ってから足止めを解く形にした。回帰時は止まらずに落ちることを両テストで実測。通常 30 回・TSan 10 回で全通過
<!-- SECTION:FINAL_SUMMARY:END -->
