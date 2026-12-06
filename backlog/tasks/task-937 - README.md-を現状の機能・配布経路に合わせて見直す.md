---
id: TASK-937
title: README.md を現状の機能・配布経路に合わせて見直す
status: To Do
assignee: []
created_date: '2026-12-06T06:02:13Z'
updated_date: '2026-12-06T06:02:25Z'
labels:
  - docs
dependencies:
  - TASK-936
references:
  - README.md
priority: medium
type: docs
ordinal: 864000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
README は GitHub で最初に読まれる文書だが、機能の追加（差分表示・比較基準の切り替え・PDF・QuickLook など）や配布経路の移行（GitHub Releases から befold.degino.com へ。ADR decision-7）に合わせて全体を見直していない。ユーザーから「現状に合わせて見直したい」と要望があった（2026-12-06）。CLI の記載は TASK-936（CLI のオプション見直し）の結果に合わせるため、それに依存させる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 README に記載した機能・対応形式・動作要件（macOS 14.2+）・インストール手順が現行の実装・配布経路と一致している
- [ ] #2 README の CLI 記載が見直し後のオプションと一致している
- [ ] #3 markdownlint-cli2 が通る
<!-- AC:END -->
