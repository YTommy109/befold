---
id: TASK-965
title: test-watchdog.sh の自己テストが、ランナーの一時的な遅れで落ちないようにする
status: Done
assignee: []
created_date: '2026-12-24T14:25:20Z'
updated_date: '2026-12-24T14:50:56Z'
field_updated_at:
  status: '2026-12-24T14:50:56.007Z'
  content: '2026-12-24T14:50:56.007Z'
labels:
  - ci
dependencies: []
references:
  - scripts/test-watchdog.sh
  - https://github.com/YTommy109/befold/actions/runs/51589126380
priority: low
type: bug
ordinal: 913000
workflow_history:
  - at: '2026-12-24T14:25:22Z'
    status: To Do
  - at: '2026-12-24T14:50:56Z'
    from: To Do
    status: Done
    checked: {ac: [1, 2, 3]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
PR #856 の CI（2026-12-24、run 51589126380 の 1 回目の build-and-test (default)）で、scripts/test-watchdog.sh --self-test が落ちた。変更は action の版だけで、このスクリプトには触れていない。後の再実行では通った。

出力（3 件とも自己テストの (b)）: 出力が続くのに終了コードが 124 / 止まっていないのに診断を作った / 出力が欠けている

見立て（未確認。落ちたのは 1 回だけ）: (b) は 1 秒ごとに出力するコマンドを --quiet-seconds 2 で動かし、打ち切らないことを見る。余裕が 1 秒ほどしかないので、ランナーが一時的に遅れると止まったと誤判定する。自己テストが落ちるとアプリのテストが始まらず、CI 全体をやり直すことになる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 落ちる条件を手元で再現するか、余裕の不足が原因だと示す実測を Notes に残している
- [x] #2 同じ遅れがあっても、出力が続くコマンドを打ち切らない
- [x] #3 本当に止まったコマンドは、今までどおり検知して診断を残す
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2 回目の失敗: PR #857 の CI（run 51603282235 の試行 2、build-and-test (default)）で、同じ 3 件が出た。PR #857 はこのスクリプトを変えていない。

手元での実測（2026-12-24）: 出力の前か途中に 5 秒の遅れを入れたコマンドを見張らせた。閾値 2 秒ではどちらも終了コード 124 で診断を作り、CI の失敗と同じ形になった。閾値 10 秒ではどちらも 0 で診断なし。10 秒の閾値で 40 秒止まるコマンドは、124 で診断を残した。CI のランナーで実際に何秒遅れたかは測っていない。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
自己テストの (b) の閾値を 2 秒から 10 秒へ、出力を 5 回から 12 回へ変えた。閾値より長く動いても打ち切らないことは、引き続き確かめている。見張りの本体と、止まったときの検知 (a)、終了コード (c) は変えていない。自己テストは約 7 秒長くなる。
<!-- SECTION:FINAL_SUMMARY:END -->
