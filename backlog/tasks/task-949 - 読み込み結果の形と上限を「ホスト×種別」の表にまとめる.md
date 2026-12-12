---
id: TASK-949
title: 読み込み結果の形と上限を「ホスト×種別」の表にまとめる
status: To Do
assignee: []
created_date: '2026-12-12T01:32:47Z'
labels:
  - refactor
  - design-audit
dependencies: []
documentation:
  - docs/dev/text-loading-dataflow.md
  - docs/adr/0009-render-pdf-with-pdfkit.md
priority: low
type: task
ordinal: 880000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で挙がった指摘。#812（`--check` が QuickLook の 2MB 上限を受け取る）の背景にある構造。

- `ViewerLoadPipeline.load(_:oneShotLoad:)` の `oneShotLoad` 1 つが、hash 計算の省略・文字コードの全量走査の短縮・QuickLook 用のサイズ上限の 3 つを兼ねている
- サイズ上限 5 つが `ContentLoader`（50MB / 10MB / 20MB / 2MB）と `NormalizedTextCache`（100MB）に分かれている
- `ViewerLoadPipeline.Outcome.full` 1 つで、テキスト・base64 化した画像・拒否理由付きの空 content を兼ねている
- 1 回の読み込みで `fileExists` → `isBinary` → `fileSize` → `readData` と何度もファイルを見に行く

#812 の修正は個別に行ってよい。このタスクは、同じ型のずれを構造で起きないようにするためのもの。PDF を Data で運ぶ方針は ADR 0009 の決定なので変えない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 読み込みの振る舞い（上限・hash・走査量）がホストの種類（アプリ・QuickLook・--check）を表す 1 つの値から導かれ、Bool の兼用が無くなる
- [ ] #2 サイズ上限がホストと種別の表として 1 か所にある
- [ ] #3 読み込み結果の型が、見つからない・拒否・テキスト・バイナリを別の case として区別する
<!-- AC:END -->
