---
id: TASK-629
title: thread-sanitizer ジョブがテスト実行中に SEGV でプロセスごと落ちる（再実行で緑）
status: Done
assignee: []
created_date: '2026-09-16T02:32:00Z'
updated_date: '2026-12-13T02:14:32Z'
labels:
  - ci
  - test-infra
dependencies: []
priority: medium
type: bug
ordinal: 826000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
main push の CI（run 35046463664 / commit 4b8e2de7）で thread-sanitizer ジョブだけが落ちた。テストの失敗は 1 件も無く（✘ 0 件、総括行 `Test run with N tests` も出ない）、✔ 1083 件／全 2062 件を出したところでプロセスが死んでいる。多数の suite が in-flight のまま巻き添えで終了した。

クラッシュ署名:

```
✔ Suite GitCommandFileIndexTests passed after 22.863 seconds.
ThreadSanitizer:DEADLYSIGNAL
==12681==ERROR: ThreadSanitizer: SEGV on unknown address 0x30009cbb2000 (pc 0x000102fb01bc bp 0x00016d77d070 sp 0x00016d77d060 T44873)
==12681==The signal is caused by a READ memory access.
```

TSan 自身がバックトレースを出し切る前に死んでおり、スタックが 1 フレームも残っていない。**この署名のまま再発しても原因を追えないのが、いま最大の障害。** スレッド ID が T44873（テスト実行 23 秒で約 4.5 万スレッド生成）なのは、TSan 下での libdispatch スレッド爆発を疑う手がかりになる（このリポジトリは BlockingWorkTests / BlockingGateTests / FileWatcherSlowOpenTests のように意図的にキューを塞ぐテストを持つ）。ただし未確認の仮説であり、TSan 内部の資源枯渇か実コードの use-after-free かも切り分けられていない。

再現性の実測:
- ローカル `swift test --sanitize=thread` を同一コミットで 2 回 → どちらも exit 0（2402 件パス）
- CI の同ジョブを再実行 → success（run 全体も completed success）
- 直近の main push / nightly 7 回はすべて success

過去の nightly 失敗 2 件（34708873857 / 33327874435）はクラッシュではなく期待値不一致・予算切れで、別物。全件パス直後のクラッシュという点では TASK-515（signal 6 / unowned 逆参照）が近いが、あちらは signal 6 でスタックも取れており署名が違うため同型の 2 件目とは数えていない。TASK-515 の申し送りにある「同じ unowned 逆参照が ViewerScriptDispatcher / BridgeMessageRouter / DirectHTMLModeController / PageZoomProjector / ViewerWindowSessionSync に残っている」は、原因候補として参照する価値がある。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 再発時にクラッシュ地点が特定できる（TSAN_OPTIONS 等で TSan にスタックを出させる、またはクラッシュレポートを artifact として保全する設定が CI に入っている）
- [x] #2 TSan 実行中のスレッド生成数が実測され、スレッド爆発が原因かどうかが肯定または否定されている
- [ ] #3 原因が特定できた場合は修正し、swift test --sanitize=thread を複数回まわして再発しないことを実測している
- [x] #4 原因が特定できない場合は、何が観測できれば着手できるかを Notes に明記して閉じている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
TASK-665 の調査で得た手がかり(2026-09-29、コード参照のみで未実測):
- withBlockingWork(BefoldKit/BlockingWork.swift)は、呼び出しごとに Thread を新規生成する(プールを使わない)。本番の git ルート解決(SidebarGitReader.repositoryRootLookup、RecentRepositoryRecorder.recordIfNeeded)がこれを通るため、ウィンドウを生成するテストの数に比例してスレッドが生まれる。AC#2 でスレッド生成数を実測するときは、最初に数える発生源の候補になる(rg 'withBlockingWork' で呼び出し元を列挙できる)
- TASK-665 では ViewerWindowControllerDiffPendingTests の足止めを AsyncGate に替え、専用スレッド 2 本を塞ぐ形をやめた。ただしクラッシュ(2026-09-16)の時点のこのテストは Thread.sleep(0.5) で、減ったのも高々 2 本。本件の原因とも対策とも数えない

調査（2026-12-13、手元 macOS 27.2.1 / M 系）:
- 前提の訂正: クラッシュ行の T44873 は「プロセス内で作ったスレッドの数」ではない。TSan の DEADLYSIGNAL 行の T は pthread_threadid_np（システム全体で単調に増える ID）。実測: -fsanitize=thread の C プログラムで NULL 近傍を読むと、自分で取った pthread_threadid_np=4767203 と同じ値が T4767203 として出た。CI のランナーは起動直後の VM なので 4.5 万前後の値は自然で、「23 秒で 4.5 万スレッド」は根拠にならない。
- クラッシュ地点 0x30009cbb2000 は TSan の自前領域: 手元の TSan プロセスの vmmap で Sanitizer 3000825d8000-300100000000（SM=ZER）に入る（同じアドレスを読んでも落ちない）。アプリのヒープ（0x1xxxxxxxxx）の use-after-free ではなく、TSan のランタイム内部の状態を読んで落ちた形に見える。ただし CI のプロセスの配置は未確認。
- スレッド数（swift test --sanitize=thread --skip befoldCLITests --skip PDF、1 秒ごとに ps -M で子孫プロセスを標本化）:
  - 幅の上限なし（クラッシュ当時の条件）: 422〜432 秒、同時スレッド数の最大 83（swiftpm-testing-helper）、中央値 10、p95 34。全件パス。
  - SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=4（現行 CI）: 119〜139 秒、最大 23。全件パス。
  - 作られたスレッドの総数（システム全体の thread ID の増分から、何もしていない 60 秒の増分 1752 = 約 29/秒を差し引いた推計）: 上限なし 約 2.4 万（36955 − 約 1.26 万）、上限 4 で 約 1.2 万（16431 − 約 0.4 万）。
  - 結論: 同時に生きているスレッドが爆発している形は否定（最大 83）。一方で、短命なスレッドを 1 回の実行で約 2 万作っている（withBlockingWork は呼び出しごとに Thread を作る。ViewerScriptDispatcher の画像埋め込みは描画のたびに通る）。この量が TSan のメタデータ側の不具合を誘発しているかは、今回のデータでは肯定も否定もできない。
- 診断の設定（AC#1）: TSAN_OPTIONS=handle_segv=0:handle_sigbus=0 にすると、TSan の処理を通さず OS がクラッシュレポート（~/Library/Logs/DiagnosticReports/*.ips）を書く。手元の実測で、例外種別（EXC_BAD_ACCESS / KERN_INVALID_ADDRESS）とシンボル付きの全スレッドのスタックが残り、書き込みは落ちた数秒後。CI の thread-sanitizer ジョブにこの設定と、失敗時に .ips を test-hang の artifact へ集める手順を足した（actionlint 通過）。ランナー上で .ips が本当に書かれるかは未確認で、使い捨てのコミットで確かめる。

CI での検証(PR #825、run 49055116822): 使い捨てコミットで PR でも TSan ジョブを動かし、テスト前に TSan 計装の C プログラムを 0x10 読みで SEGV させた。artifact test-hang-tsan-attempt1/crash-reports/ に .ips が 1 件入り、EXC_BAD_ACCESS / SIGSEGV(KERN_INVALID_ADDRESS at 0x10)、落ちたスレッドのスタックは main (crash.c:2) までシンボル付きで読めた。使い捨てコミットは revert 済み(73dbba9b)。

原因は特定できない(再現しない)ため AC#3 ではなく AC#4 で閉じる。再発時に見るもの:
1. artifact test-hang-tsan-attempt*/crash-reports/*.ips の落ちたスレッド(triggered)のスタック。先頭が libclang_rt.tsan_osx_dynamic.dylib のフレームなら TSan ランタイム内部の不具合、アプリ・テストのフレームなら該当箇所の解放後アクセス等を疑う
2. 落ちたアドレスが TSan の Sanitizer 領域(手元実測で 0x3000...〜0x3001...)に入るか
3. 落ちたスレッドや他スレッドのスタックに withBlockingWork が作る Thread が含まれるか(短命スレッドの大量生成 = 1 回の実行で約 1.2〜2.4 万との相関)。含まれるなら withBlockingWork をスレッドプール化する修正を検討する
これらが観測できれば、原因の切り分けと修正に着手できる。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
thread-sanitizer ジョブの SEGV でスタックが残らない問題に対し、TSAN_OPTIONS=handle_segv=0:handle_sigbus=0 で OS のクラッシュレポートを残し、失敗時に artifact へ集める設定を入れた(CI 上で .ips の収集とシンボル付きスタックを確認)。クラッシュ行の T 番号はスレッド数ではなくシステム全体のスレッド ID と判明し、同時スレッド数は最大 83 / 23 でスレッド爆発は否定した。再現しないため原因修正はせず、再発時に観測すべき点を Notes に記して閉じる。
<!-- SECTION:FINAL_SUMMARY:END -->
