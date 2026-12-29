---
id: TASK-972
title: swift test が途中で終わったときに、CI が成功と判定しないようにする
status: Done
assignee: []
created_date: '2026-12-28T13:12:59Z'
updated_date: '2026-12-29T10:52:36Z'
field_updated_at:
  status: '2026-12-29T09:07:30.636Z'
  content: '2026-12-29T10:52:36.578Z'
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
  - at: '2026-12-29T08:32:01Z'
    from: To Do
    status: In Progress
  - at: '2026-12-29T08:54:40Z'
    checked: {ac: [1, 2, 3, 4, 5]}
  - at: '2026-12-29T08:54:41Z'
    checked: {ac: [6]}
  - at: '2026-12-29T09:07:30Z'
    from: In Progress
    status: Done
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
- [x] #1 テストが途中で終わり終了コードが 0 のとき、CI のテストのステップが失敗し、理由がログに出る
- [x] #2 4 つのテストターゲットと、CI の 2 ジョブ（通常と thread-sanitizer）のすべてに効く
- [x] #3 全テストが成功した回と、known issue を含む回は、これまでどおり成功になる
- [x] #4 テストの失敗と、出力が止まったときの 124 は、これまでの終了コードのまま返る
- [x] #5 途中で終わった出力を検知できることを、self-test が確かめている
- [x] #6 --filter に一致するテストが 0 件で終了コードが 0 のときも、CI のテストのステップが失敗し、理由がログに出る
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
結論: `scripts/test-watchdog.sh` を swift test 専用とし、終了コード 0 なら常に完了の行を求める。無ければ 125 を返す。オプションも、コマンドの見分けも持たない。

## 変える場所(設計レビュー反映後)

1. `scripts/test-watchdog.sh`
   - 子の終了コードが 0 のときだけ、`Test run with [1-9][0-9]* tests?( in [0-9]+ suites?)? passed after ` がログにあるかを見る。grep には `LC_ALL=C` を付ける(同じ行に不正な UTF-8 が混ざると一致しないため)
   - 無いときは改行を 1 つ出してから `::error::` で理由を出し、未完了のテストを `awk 'NR <= 40'` で先頭 40 件まで続け、125 を返す(`head` は件数が多いと SIGPIPE で 141 になる)
   - 0 以外の終了コードと、止まったときの 124 は今の経路のまま
2. 同じファイルの self-test に、途中終了(3000 件)、成功、known issue、不正な UTF-8、0 件一致の 2 つの形を足す
3. `PackageProjectTargetParityTests`: ci.yml の `--filter` の行がすべて test-watchdog.sh を通ることを見る

## 0 件一致は失敗にする

- CI の 8 か所は、必ずテストがあるターゲットを指す。0 件はターゲット名の変更か正規表現の誤りであり、今は終了コード 0 で通る
- 特別扱いしないほうが判定も 1 つで済む
- 影響: 手元でこのスクリプトを通し、一致しない --filter を渡すと 125 になる。素の `swift test` には影響しない

## 採らなかった案

- 引数から `swift test` かどうかを見分ける(当初案): 呼び出し元は CI の 8 行と self-test だけで、見分ける相手がいない。`swift --package-path X test` のような書き方に変わると黙って効かなくなる
- `--require-completion` のようなオプション: 8 か所のどれかで渡し忘れると、黙って効かなくなる
- 別のスクリプトで包む・ci.yml で出力を grep する: 出力の全文は test-watchdog.sh だけが持っていて、二重に持つことになる

## 前提と裏付け(実測 2026-12-29、Swift 6.4.4、一時的なテストは削除済み)

- 途中で終わって 0 になる現象は、`NSApp.postEvent` で mouseUp を積む形で再現した。積んだテスト自体は passed になり、次のテストの started を最後に出力が途切れて終了コード 0。`exit(0)` を呼ぶテストも同じ形
- 出力の形: 成功 `✔ Test run with 1 test in 1 suite passed after ...`、known issue `━ Test run with ... passed after ... with 1 known issue.`、失敗 `✘ Test run with ... failed after ...`(終了コード 1)、0 件 `warning: No matching test cases were run`(終了コード 0、Test run の行なし)
- 案をスクリプトの写しに入れて試した: 途中で終了 125 / exit(0) 125 / known issue 0 / 失敗 1 / 成功 0 / 0 件 125 / swift 以外 0
- CI のログには XCTest 側の `Test Suite 'Selected tests' passed` と `Executed 0 tests` も出るが、`Test run with` を含まないので混ざらない
- 直近の成功した CI 25 回のうち、テストのジョブが見つかったのは 7 回・13 ジョブ。どのジョブも開始 4・完了 4 で、見逃しは無く、この判定で落ちる回も無い

## 未確認

- CI の Xcode 26.6 での 0 件一致の出力。`Test run with 0 tests ... passed` と出ても、件数を 1 以上に限るので 125 になる
- 25 回より前の CI での見逃し
- Swift の更新で完了の行の文言が変わると、成功した回も 125 で落ちる(黙って効かなくなる側には倒れない)
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装(2026-12-29):
- 設計レビューを受け、`swift test` の見分けをやめて、終了コード 0 なら常に完了の行を求める形にした
- 変更前のスクリプトで self-test を回すと、途中終了と 0 件一致のケースが落ちた(125 でなく 0)
- 守りを 1 つずつ外すと self-test が落ちることも確かめた: `awk` を `head -n 40` に戻すと 141、`LC_ALL=C` を外すと不正な UTF-8 の成功が 125、先頭の改行を外すと `::error::` が行頭に来ない。`head` の退行は、短いテスト名の 3000 件(約 30 KB)ではパイプのバッファに収まって捕まらず、名前を長くした
- ci.yml の 1 行を test-watchdog.sh を通さない形に変えると、`everyTestTargetRunsInCIAndTheScheme` が落ちた(変更は戻した)
- 実際の swift test(一時的なテスト、削除済み): postEvent で途中終了 → 125 と `bAfter()`、0 件一致 → 125
- 4 ターゲットを 1 つずつスクリプト経由で実行し、すべて終了コード 0: befoldTests 2186 件(known issue 1)、befoldWebKitTests 9 件、befoldPDFTests 92 件、befoldCLITests 85 件
- shellcheck は SC2064 の 1 件だけで、main と同じ。swiftlint は main との差分なし。xcodebuild は成功
- docs/dev への反映は不要(このスクリプトの説明は docs/dev に無い)。CLAUDE.md とも食い違わない
- 完了の行の形は、main で成功した thread-sanitizer の 4 回(run 52481867632 / 52159129658 / 51995498350 / 51945806985)、4 ターゲットの計 16 行が判定の正規表現に一致することを、レビュー係がログで確認した
- 新しいスクリプトを通した GitHub Actions 上での実行: main の CI(run 52491924833、ce363018)で、thread-sanitizer を含む 3 ジョブとも 4 ターゲットが完了し、成功と判定された
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
test-watchdog.sh を swift test 専用とし、終了コードが 0 でも完了の行(Test run with N tests ... passed)が無ければ、理由と未完了のテストを出して 125 で失敗にするようにした。--filter に一致するテストが 0 件のときも同じ。0 以外の終了コードと、止まったときの 124 は変えていない。self-test に途中終了・成功・known issue・0 件一致などのケースを足し、ci.yml の --filter の行がすべてこのスクリプトを通ることを PackageProjectTargetParityTests が見る。手元では 4 ターゲットとも終了コード 0。残るリスク: Swift の更新で完了の行の文言が変わると、成功した回も 125 で落ちる。
<!-- SECTION:FINAL_SUMMARY:END -->
