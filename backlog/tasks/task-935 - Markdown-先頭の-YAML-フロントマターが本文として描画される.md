---
id: TASK-935
title: Markdown 先頭の YAML フロントマターが本文として描画される
status: To Do
assignee: []
created_date: '2026-12-05T13:43:46Z'
labels: []
dependencies: []
priority: medium
type: bug
ordinal: 862000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
先頭に YAML フロントマター（--- で挟んだ type/title/description/tags 等）を持つ .md をレンダリングビューで開くと、フロントマターが本文として描画される。1 行目の --- が水平線になり、2 行目以降が段落としてまとまり、閉じの --- がその段落を Setext 見出し（h2）にする。結果、メタ情報が太字の大きな 1 段落として本文の先頭に出る。GitHub・VS Code プレビュー・Obsidian などはフロントマターを本文として描画しないため、befold だけ見た目が崩れる。markdownlint は検査ツールで描画に影響しないので、設定変更では解消しない。2026-12-05 時点で、viewer-src と BefoldKit の Markdown 描画経路にフロントマターを扱う処理は無い（grep で確認。同梱 mermaid 内の処理は .mmd 用で .md には効かない）。表示方法（非表示 / GitHub 風の表 / 折りたたみ）は着手時に決める。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 ファイル先頭の --- から閉じの --- までのフロントマターが、本文の水平線・見出し・段落として描画されない
- [ ] #2 閉じの --- が無い文書や、先頭以外の --- は従来どおり水平線や Setext 見出しとして描画される
- [ ] #3 フロントマターを持つ文書でも、ソースビューの行番号・目次・スクロール位置の対応がずれない
- [ ] #4 上記の判定と描画をテストで固定する
<!-- AC:END -->
