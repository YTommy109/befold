---
id: TASK-946
title: Swift から WebView への描画命令と設定を、1 通のスナップショットと完了応答で送る形にする
status: Done
assignee: []
created_date: '2026-12-12T01:31:46Z'
updated_date: '2026-12-12T10:53:52Z'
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
- [x] #1 本文以外の表示オプションと設定は、描画のたびに 1 つのスナップショットとしてまとめて送られ、個別のセッターの送信順に依存しない
- [x] #2 viewer.html を読み込み直すたびに、その時点の設定値が送られる（生成時の値の焼き込みに依存しない）
- [x] #3 JS の評価はすべて readiness のゲートを持つ 1 つの口を通る
- [x] #4 ズームの範囲と刻みの情報源が 1 つになる
- [x] #5 docs/dev/viewer-rendering-dataflow.md が新しい経路に合わせて更新されている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
サブタスク 946.1（AC#2 / #4、PR #821）、946.2（AC#3、PR #822）、946.3（AC#1 / #5）で完了。AC#1 の「設定」のうち、窓の設定値（コードフォント・CSV 数値表示など）は描画ごとではなく viewer.html の読み込みごとに注入する形（946.1）で、描画ごとのスナップショットは表示オプションに限った。JS 完了の応答でミラーを確定する案は合意のうえ対象外とした。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
#813 を発端に、Swift から viewer.js への値の渡し方を 3 つの経路へ整理した。設定値は viewer.html を読み込むたびにその時点の値で注入する（946.1）。JS の評価は準備完了のゲートとログを持つ ViewerScriptPort に集めた（946.2）。表示オプションは描画のたびにスナップショットとして render と一緒に渡す（946.3）。ズームの範囲と刻みの情報源は Swift の ZoomLimits だけになった。
<!-- SECTION:FINAL_SUMMARY:END -->
