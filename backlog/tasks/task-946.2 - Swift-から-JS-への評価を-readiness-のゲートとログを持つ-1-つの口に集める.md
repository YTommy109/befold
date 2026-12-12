---
id: TASK-946.2
title: Swift から JS への評価を readiness のゲートとログを持つ 1 つの口に集める
status: To Do
assignee: []
created_date: '2026-12-12T08:24:30Z'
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
- [ ] #1 本体アプリと QuickLook の JS 評価は、readiness のゲートを持つ 1 つの口だけを通る（WKWebView の evaluateJavaScript を直接呼ぶ箇所がその口の外に無い）
- [ ] #2 その口は評価の失敗をログに残す
- [ ] #3 ゲートを迂回する呼び出しを足すと落ちる検査かテストがある
<!-- AC:END -->
