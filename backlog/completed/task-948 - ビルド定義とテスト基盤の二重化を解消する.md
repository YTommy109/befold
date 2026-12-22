---
id: TASK-948
title: ビルド定義とテスト基盤の二重化を解消する
status: Done
assignee: []
created_date: '2026-12-12T01:32:04Z'
updated_date: '2026-12-14T02:28:36Z'
labels:
  - ci
  - design-audit
dependencies: []
priority: medium
type: task
ordinal: 875000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で挙がった、ビルド・テスト・検査の基盤に関する指摘をまとめる親タスク。症状が出るたびに迂回や検査を足してきた結果、同じ情報が複数の場所にあり、構造で防げるものを検査で防いでいる。個別の作業はサブタスクに分ける。
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-14 サブタスク 4 件を完了。948.2 の当初の AC1・AC3 は、リリースされる .app の同梱の形に関わるため、利用者の判断で TASK-954・TASK-955 に分けた（親子関係は付けていない）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ビルド・テスト・検査の基盤の二重化のうち、CI での xcodegen/xcodebuild（948.1）、版数の情報源の一本化（948.2）、実 WebKit・PDFView のテストのターゲット分離と CI のプロセス分離（948.3）、検査の入口の一本化と CI の対象パスの一本化（948.4）を済ませた。ターゲット依存と pin の一本化は TASK-954、CLI と viewer リソースの切り離しは TASK-955 に残る。
<!-- SECTION:FINAL_SUMMARY:END -->
