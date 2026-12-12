---
id: TASK-946.3
title: 表示オプションを描画ごとに 1 つのスナップショットとして render に渡し、個別のセッターを消す
status: To Do
assignee: []
created_date: '2026-12-12T08:24:33Z'
labels:
  - refactor
dependencies:
  - TASK-946.2
parent_task_id: TASK-946
priority: medium
type: task
ordinal: 888000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ViewerScriptDispatcher.sendDisplayOptions が setLineNumbers / setViewMode / setDiff / setDiffLayout / _mmdSetTruncated / _mmdSetRenderDocPath / _mmdSetRestoreScroll を送信済みミラーとの差分だけ送り、最後に位置引数の render(content, type, lang) を呼ぶ。JS 側（view-options.ts、doc-path.ts、scroll.ts）は「直後に必ず render が来る」順序に頼っている。確定漏れの連鎖 TASK-320→334→336 はこの構造から出た。追記（appendChunk）の経路は性能上必要なので残す（docs/dev/markdown-append-performance.md）。JS の描画完了を待ってミラーを確定する「完了応答」は、2026-12-12 にユーザーと相談して範囲外とした。TASK-946 の分割の 3 つ目（AC #1・#5 を担う）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 本文以外の表示オプションは描画のたびに 1 つのスナップショットとして render と同じ呼び出しで渡され、個別のセッターの送信順に依存しない
- [ ] #2 JS の setLineNumbers / setViewMode / setDiff / setDiffLayout と、render 直前に送るセッターが消える
- [ ] #3 QuickLook の 1 回描画も同じスナップショットの形で描画する
- [ ] #4 docs/dev/viewer-rendering-dataflow.md が 946.1〜946.3 の新しい経路に合わせて更新されている
<!-- AC:END -->
