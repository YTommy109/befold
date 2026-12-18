---
id: TASK-946.2
title: Swift から JS への評価を readiness のゲートとログを持つ 1 つの口に集める
status: Done
assignee: []
created_date: '2026-12-12T08:24:30Z'
updated_date: '2026-12-12T09:37:27Z'
labels:
  - refactor
dependencies:
  - TASK-946.1
parent_task_id: TASK-946
priority: medium
type: task
ordinal: 887000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
evaluateJavaScript を呼ぶ経路が散らばっている。ゲートとログの両方を通るのは ViewerScriptDispatcher だけで、WebViewDocumentRenderer（コードフォント・CSV・検索バー・ズーム操作）、ViewerRenderer.handleRename、ReferenceResolutionQueue、PageZoomProjector はゲートかログのどちらか、または両方を通らない。読み込み中に評価すると関数が未定義で失敗し、その失敗はどこにも残らない。TASK-946 の分割の 2 つ目（AC #3 を担う）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 本体アプリと QuickLook の JS 評価は、readiness のゲートを持つ 1 つの口だけを通る（WKWebView の evaluateJavaScript を直接呼ぶ箇所がその口の外に無い）
- [x] #2 その口は評価の失敗をログに残す
- [x] #3 ゲートを迂回する呼び出しを足すと落ちる検査かテストがある
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針: 新しい型 ViewerScriptPort（BefoldRenderKit、ViewerRenderer が lazy に所有）を、RenderSurface.evaluateScript / callScript を呼ぶ唯一の場所にする。失敗は Logger(category viewer-script) に用途ラベル付きで残す（ViewerScriptDispatcher の private evaluate をここへ移す）。
- send(_:label:onResult:): runWhenReady を通し、その時点の renderer.surface へ評価する。reveal・handleRename・ReferenceResolutionQueue・PageZoomProjector・SurfaceSettingsProjector と、アプリ側 WebViewDocumentRenderer の全 JS 送信（ズーム操作・検索・ジャンプ・スクロール位置の取得）がこれを使う。結果が要るのはスクロール位置の取得だけなので onResult で返す（RenderSurface.evaluateScript の completion を Result<Any?, Error> にする）。
- evaluate(_:label:on:): 既に runWhenReady の中にいる経路（ViewerScriptDispatcher の描画、OneShotRenderer の 1 回描画）用。送り先の面を呼び出し側が捕まえている（OneShot は load ごとの面、TASK-334/336 の同期区間を保つ dispatcher）。
- call(_:label:on:) async: OneShot の render 完了待ちと、QuickLook の描画完了の待ち（PreviewViewController の evaluateJavaScript("1")）。QuickLook は OneShotRenderer 経由で呼ぶ。
- 迂回の検出: Swift Testing のテストでソースを走査し、evaluateJavaScript / callAsyncJavaScript は WebKitRenderSurface.swift だけ、.evaluateScript( / .callScript( は ViewerScriptPort.swift だけに現れることを確かめる（コメント行は除く）。

設計レビュー（/review-design）:
1 判定の真実の源: 新しい判定は無い。ゲートは既存の ViewerReadinessGate（読み込み完了の事実）を使う。
2 不変条件: dispatcher の「送信とミラー確定を await 無しの一続きに」（TASK-334/336）を崩さない。evaluate(on:) は同期で、ゲートの保留も起こさない。
3 消費経路: evaluate 系の呼び出しは rg で全列挙した（本体 7 か所・アプリ 3 か所・QuickLook 1 か所）。全部を移す。テストが迂回を検出する。
4 表示: 新しい状態は無い。
5 順序: 新たにゲートを通る送信（rename・参照解決の応答・アプリ側の操作）は、読み込み中なら読み込み後へ回る。これまでは読み込み中のページへ評価して捨てられていた。参照解決の応答は読み直しの世代で弾かれる（invalidate と markNotReady は同じ所で起きる）。直接 HTML モード中は従来どおり準備済み扱いで、外部の文書へ評価して失敗する（今回からログに残る）。
6 高頻度: 追加の仕事は無い（クロージャ 1 つの包み）。
7 測るもの: 迂回の検出はソースの字句で見る。呼び出しの実体（WKWebView の API 名）と同じものを測っている。
8 世代: 参照解決の世代はそのまま。
9 粒度: port は renderer ごと。共有しない。
10 行数: ViewerRenderer 387/400。lazy var 1 つと、reveal・rename の行は減る方向。ViewerScriptDispatcher は private evaluate とロガーが抜けて減る。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装: ViewerScriptPort（ViewerRenderer.scripts）を RenderSurface.evaluateScript / callScript の唯一の呼び出し元にした。send はゲート付きでログを残し、dispatcher と OneShot は evaluate(on:) / call(on:) を使う。RenderSurface.evaluateScript の completion を Result<Any?, Error> にし、スクロール位置の取得も同じ口で結果を受ける。QuickLook の描画完了待ちは OneShotRenderer.waitUntilIdle へ移した。
挙動の変化: rename・参照解決の応答・アプリ側の操作は、読み込み中なら読み込み後へ回る（従来は読み込み中のページへ評価して捨てていた）。参照解決のテストは「JS が要求を出すのは読み込み後」に合わせて markReady してから始めるよう直した。
責務レビュー: High / Medium なし。Low 1（dispatcher に 1 行の中継 evaluate が残る）は、10 か所の呼び出しを短く保つため残した。
検証: 修正を戻すと落ちる — send のゲートを外すと sendWaitsForReadiness が失敗。アプリ側に evaluateJavaScript を直接書くと evaluationGoesThroughThePort が失敗。テスト PDF 以外 2064 + 83、PDF 103 が通過（known issue 1）。xcodebuild 成功。ViewerRenderer グループ 385/400。
文書: viewer-rendering-dataflow.md に「JS 評価の口」節、rules/product-code.md と quicklook.md の評価の記述を更新。native-app-design.md は BefoldRenderKit の内部型を列挙していないため更新不要。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Swift から viewer.js への評価を ViewerScriptPort の 1 つの口に集めた。準備完了まで保留し、失敗はログに残す。迂回はソースを走査するテストで検出する。
<!-- SECTION:FINAL_SUMMARY:END -->
