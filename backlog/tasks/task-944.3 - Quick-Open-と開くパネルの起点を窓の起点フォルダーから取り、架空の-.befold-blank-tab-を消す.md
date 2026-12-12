---
id: TASK-944.3
title: Quick Open と開くパネルの起点を窓の起点フォルダーから取り、架空の .befold-blank-tab を消す
status: To Do
assignee:
  - '@claude'
created_date: '2026-12-12T02:33:06Z'
labels: []
dependencies:
  - TASK-944.2
parent_task_id: TASK-944
priority: medium
ordinal: 885000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-944 の 3 段目。文書の無い窓の Quick Open は、サイドバーのフォルダー直下に置いた架空のファイル（.befold-blank-tab）を起点にしている。Quick Open の環境がファイルの URL しか受け取らないため。944.2 の後は窓が 1 種類なので、起点フォルダー（文書の親、無ければサイドバーのフォルダー）を窓が返せば、架空のファイルは要らない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Quick Open と開くパネルの初期フォルダーが、窓の起点フォルダー 1 つから決まる
- [ ] #2 .befold-blank-tab が無くなり、文書の無い窓の Quick Open がサイドバーのフォルダーを起点に候補を出す
- [ ] #3 docs/dev/native-app-design.md の窓の構成が更新されている
<!-- AC:END -->
