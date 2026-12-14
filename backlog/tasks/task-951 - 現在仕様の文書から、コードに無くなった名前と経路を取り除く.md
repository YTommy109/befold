---
id: TASK-951
title: 現在仕様の文書から、コードに無くなった名前と経路を取り除く
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T01:32:51Z'
updated_date: '2026-12-14T11:29:11Z'
labels:
  - docs
  - design-audit
dependencies: []
priority: low
type: docs
ordinal: 882000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で、現在仕様の層（docs/dev）がコードとずれていることが分かった。現在仕様は「今」を表す単一の情報源なので、ずれたままだと読み手が存在しないものを前提にする。

- `docs/dev/viewer-rendering-dataflow.md` に、コードから消えた `_renderPdf`（pdf の行）と JS→Swift メッセージ `scrollPositionChanged` が残っている
- `docs/dev/text-loading-dataflow.md` が、存在しない `LineChunkReader` を現行の流れとして図示している（コードでは 0 件、文書では 6 件）。サイズ表でも markdown を非行指向に分類している
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 viewer-rendering-dataflow.md に _renderPdf と scrollPositionChanged が現行の経路として書かれていない
- [x] #2 text-loading-dataflow.md の図と表が現在の読み込み経路（LineChunkReader を含まない）に合っている
- [x] #3 markdownlint-cli2 と scripts/check-doc-citations.sh が通る
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. text-loading-dataflow.md を ViewerLoadPipeline.load の現行経路だけの文書にする（LineChunkReader の旧フロー・責務比較・既存バグ表・現行/新の比較列を削除。比較は 2026-07-16 の設計スナップショットにある）
2. viewer-rendering-dataflow.md の PDF 経路（blob iframe）を PDFView 経路へ、JS→Swift メッセージを ViewerBridgeMessage に合わせる
3. 同じ文書の他の実在しない名前（_renderCode / _mmdRenderedAs / base64ToBytes / viewer.js 等）も直す
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
旧フローの比較・既存バグへの影響の表は移行の経緯でスナップショット層に属するため、現在仕様からは削除した（spec 2026-07-16 に LineChunkReader の記述 9 件あり）。
AC で挙がった名前のほかに、同種のずれ（FileType が 9 ケース・xml の isChunkable・Outcome.binary・_renderCode→_renderSource・_mmdRenderedAs→_mmdDocument.recordShape・_mmdFindRun/_mmdIsTruncated/textCache・ISO-8859-1 固定フォールバック・存在しない viewer.js）も直した。
検証: 2 文書のバッククォート内識別子 136 件すべてが BefoldApp に 1 件以上ある（rg -l -F、viewer-bundle.js / *.min.js 除外）。markdownlint-cli2 exit 0、scripts/check-doc-citations.sh exit 0。
範囲外: docs/dev/rules/product-code.md にも viewer.js の言及が残る。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
現在仕様の 2 文書から、コードに無くなった名前と経路を取り除いた。text-loading-dataflow.md は ViewerLoadPipeline.load を入口とする現行の読み込み経路（PDF の .binary、xml の全量切り替え、normalizeFully: false の増分正規化、ChunkBoundary、DisplayState→applyDisplayState）だけを図示する形に書き直し、移行前との比較は設計スナップショットへの参照にした。viewer-rendering-dataflow.md は PDF を PDFView 経路へ、JS→Swift メッセージを ViewerBridgeMessage の 7 件へ合わせ、実在しないビルダー名・記録先・viewer.js を直した。markdownlint・引用検査は通過。docs/dev/rules/product-code.md の viewer.js は範囲外として残した。
<!-- SECTION:FINAL_SUMMARY:END -->
