---
id: TASK-972
title: swift test が途中で終わったときに、CI が成功と判定しないようにする
status: To Do
assignee: []
created_date: '2026-12-28T13:12:59Z'
labels: []
dependencies: []
references:
  - scripts/test-watchdog.sh
  - TASK-970
priority: medium
type: bug
ordinal: 919000
workflow_history:
  - at: '2026-12-28T13:13:01Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
swift test は、テストの途中でプロセスが終わっても終了コード 0 を返すことがある。scripts/test-watchdog.sh は子の終了コードをそのまま返し、完了を示す行（Test run with ... passed）を確かめないので、CI が見逃す可能性がある。

裏付け:
- 実測（TASK-970 の作業中）: テストから NSApp.postEvent で mouseUp を積んだとき、途中で終わったのに終了コードが 0 になった。
- コード参照: scripts/test-watchdog.sh の run_with_watchdog は wait の終了コードを返すだけで、出力の内容を見ない。ci.yml の 2 ジョブは、4 つのテストターゲットをすべてこのスクリプト経由で回す。
- 未確認: 過去の CI で実際に見逃した回があるか。途中で終わる仕組み。

test-watchdog.sh は swift test 以外のコマンドも受け取るため（self-test が使う）、完了の判定をどこに置くかは着手時に決める。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 テストが途中で終わり終了コードが 0 のとき、CI のテストのステップが失敗し、理由がログに出る
- [ ] #2 4 つのテストターゲットと、CI の 2 ジョブ（通常と thread-sanitizer）のすべてに効く
- [ ] #3 全テストが成功した回と、known issue を含む回は、これまでどおり成功になる
- [ ] #4 テストの失敗と、出力が止まったときの 124 は、これまでの終了コードのまま返る
- [ ] #5 途中で終わった出力を検知できることを、self-test が確かめている
<!-- AC:END -->
