---
id: TASK-951
title: 現在仕様の文書から、コードに無くなった名前と経路を取り除く
status: To Do
assignee: []
created_date: '2026-12-12T01:32:51Z'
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
- [ ] #1 viewer-rendering-dataflow.md に _renderPdf と scrollPositionChanged が現行の経路として書かれていない
- [ ] #2 text-loading-dataflow.md の図と表が現在の読み込み経路（LineChunkReader を含まない）に合っている
- [ ] #3 markdownlint-cli2 と scripts/check-doc-citations.sh が通る
<!-- AC:END -->
