---
id: TASK-965
title: test-watchdog.sh の自己テストが、ランナーの一時的な遅れで落ちないようにする
status: To Do
assignee: []
created_date: '2026-12-24T14:25:20Z'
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
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
PR #856 の CI（2026-12-24、run 51589126380 の 1 回目の build-and-test (default)）で、scripts/test-watchdog.sh --self-test が落ちた。変更は action の版だけで、このスクリプトには触れていない。後の再実行では通った。

出力（3 件とも自己テストの (b)）: 出力が続くのに終了コードが 124 / 止まっていないのに診断を作った / 出力が欠けている

見立て（未確認。落ちたのは 1 回だけ）: (b) は 1 秒ごとに出力するコマンドを --quiet-seconds 2 で動かし、打ち切らないことを見る。余裕が 1 秒ほどしかないので、ランナーが一時的に遅れると止まったと誤判定する。自己テストが落ちるとアプリのテストが始まらず、CI 全体をやり直すことになる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 落ちる条件を手元で再現するか、余裕の不足が原因だと示す実測を Notes に残している
- [ ] #2 同じ遅れがあっても、出力が続くコマンドを打ち切らない
- [ ] #3 本当に止まったコマンドは、今までどおり検知して診断を残す
<!-- AC:END -->
