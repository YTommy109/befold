---
id: TASK-948.4
title: 検査スクリプトを 1 つの入口にまとめ、pre-commit と CI から同じものを呼ぶ
status: To Do
assignee: []
created_date: '2026-12-12T01:32:29Z'
labels:
  - ci
  - design-audit
dependencies: []
parent_task_id: TASK-948
priority: low
type: chore
ordinal: 879000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
検査スクリプトが 16 本あり、pre-commit（`scripts/setup-git-hooks.sh`）が 12 本を直列に呼ぶ。`check-doc-symbols`、`check-doc-citations`、`check-task-id-uniqueness`、`check-analytics-query-guard` は CI で走らないため、手元のフックを通らないコミットは素通りする。CI の対象パスの一覧が `on.push.paths`・`on.pull_request.paths`・`changes` ジョブの正規表現の 3 か所に重複し、同期をコメントに頼っている。一度きりの掃除スクリプト `clean-test-defaults.sh` も残っている（2026-12-12 時点）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 pre-commit と CI が同じ 1 つの入口から同じ検査一式を実行する
- [ ] #2 CI の対象パスの定義が 1 か所にある
- [ ] #3 役目を終えた一度きりのスクリプトが削除されている
<!-- AC:END -->
