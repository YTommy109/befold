---
id: TASK-948.3
title: 単体テストと実 WebKit・PDFKit を使う統合テストを別ターゲットに分ける
status: To Do
assignee: []
created_date: '2026-12-12T01:32:27Z'
labels:
  - test
  - design-audit
dependencies: []
parent_task_id: TASK-948
priority: medium
type: task
ordinal: 878000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
befoldTests は 350 ファイル・約 46,600 行・約 2,150 件（2026-12-12 時点）で、純粋ロジックのテストと、実 WKWebView（37 ファイル）・PDFView（17 ファイル）を使う統合テストが 1 つのターゲットに同居している。症状が出るたびに、CLI の分離（TASK-664）、PDF の分離（TASK-907、`--skip PDF` / `--filter PDF` と命名規約・`PDFTestIsolationGuardTests`）、watchdog、strict プールのレッグを足してきた。TASK-607（並列実行で MainActor が詰まり didFinish が遅れる）は未解決。CLAUDE.md のテスト規約は「WebView/GUI 層は自動テスト対象外」と書いているが、実態と合っていない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 実 WKWebView・PDFView・Distributed Notification を使うテストが、単体テストとは別のターゲットにあり、CI で直列の別ジョブとして実行される
- [ ] #2 PDF を名前に含めるという命名規約と PDFTestIsolationGuardTests が不要になり、取り除かれている
- [ ] #3 CLAUDE.md のテスト規約が実態に合わせて更新されている
<!-- AC:END -->
