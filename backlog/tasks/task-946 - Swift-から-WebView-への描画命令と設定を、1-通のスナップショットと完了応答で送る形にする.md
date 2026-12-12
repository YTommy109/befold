---
id: TASK-946
title: Swift から WebView への描画命令と設定を、1 通のスナップショットと完了応答で送る形にする
status: To Do
assignee: []
created_date: '2026-12-12T01:31:46Z'
labels:
  - refactor
  - design-audit
dependencies: []
documentation:
  - docs/dev/viewer-rendering-dataflow.md
  - docs/adr/0002-presentation-state-and-capabilities.md
  - docs/adr/0009-render-pdf-with-pdfkit.md
priority: medium
type: task
ordinal: 873000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で挙がった指摘。表示オプションを機能ごとに足してきた結果、Swift と JS の間が「個別のセッター＋送信済みミラー」になっている。

- `ViewerScriptDispatcher.sendDisplayOptions` が `setLineNumbers` / `setViewMode` / `setDiff` / `setDiffLayout` / `_mmdSetTruncated` などをミラーとの差分だけ送り、最後に位置引数の `render(content, type, lang)` を呼ぶ。JS 側（`viewer-src/view-options.ts`）は「直後に必ず render が来る」順序に頼っている。確定漏れの連鎖 TASK-320→334→336 はこの構造から出た
- 設定が WebView へ届く経路が 3 本ある: 生成時の user script への焼き込み（`ViewerWebViewFactory`）、`_mmdInit*` による読み直し、描画ごとのセッター。#813（HTML 表示から戻ると設定が古い値に戻る）はここから出ている
- 世代番号が `ViewerStore`・`ViewerRenderer`・JS の `_mmdLatestRender`・`ReferenceResolutionQueue` の 4 層にある。本体の描画は完了応答を待たないため、ミラーは送った時点で確定する
- `evaluateJavaScript` を呼ぶ Swift ファイルが 8 本あり、`WebViewDocumentRenderer.evaluate` は readiness のゲートとログを迂回している
- 公開関数は `_mmd*` の 39 種類（Mermaid 専用だった頃の名残の名前）で、整合を成果物を正規表現で読む契約テストで守っている。`render.ts` の振り分けは shape 文字列の if 連鎖で、第 3 引数 lang は種別ごとに意味が変わる
- ズームの範囲と刻みが `ZoomStore` と `viewer-src/zoom.ts` の両方にある

追記（appendChunk）の経路は性能上必要なので残す（docs/dev/markdown-append-performance.md）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 本文以外の表示オプションと設定は、描画のたびに 1 つのスナップショットとしてまとめて送られ、個別のセッターの送信順に依存しない
- [ ] #2 viewer.html を読み込み直すたびに、その時点の設定値が送られる（生成時の値の焼き込みに依存しない）
- [ ] #3 JS の評価はすべて readiness のゲートを持つ 1 つの口を通る
- [ ] #4 ズームの範囲と刻みの情報源が 1 つになる
- [ ] #5 docs/dev/viewer-rendering-dataflow.md が新しい経路に合わせて更新されている
<!-- AC:END -->
