---
id: TASK-954
title: ターゲットの依存と外部パッケージの pin を Package.swift の 1 か所にまとめる
status: To Do
assignee: []
created_date: '2026-12-14T02:28:04Z'
updated_date: '2026-12-14T02:30:57Z'
labels:
  - refactor
  - design-audit
dependencies: []
priority: low
type: task
ordinal: 900000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-948.2 から分けた（AC1）。ターゲットの依存と libgit2 1.9.2 の pin が BefoldApp/Package.swift と BefoldApp/project.yml の両方に手で書かれ、コメントで同期を申し送っている。scripts/check-app-no-cli-dependency.sh も 2 つを別々に検査している。

一本化の候補は、project.yml（XcodeGen）がローカルの Package.swift をパッケージとして読み、各ターゲットが library product に依存する形。ただし SPM の library product は既定で静的リンクなので、いまの同梱の形（BefoldKit・BefoldPDFProbe・BefoldRenderKit の動的 framework を Contents/Frameworks に置き、QuickLook の appex が rpath で共有する形）が変わる。次がこの形を前提にしているので、あわせて見直す。
- release.yml の scripts/check-app-rpath-frameworks.sh と scripts/check-app-universal.sh
- Sparkle.framework の再署名の手順
- appex の LD_RUNPATH_SEARCH_PATHS
- CGitShim の HEADER_SEARCH_PATHS の回避策（SourcePackages/checkouts を直に指している）
- テストホスト（befold.app）を使う befoldTests / befoldPDFTests

着手の前に、.tmp/ 配下の derived data で試作し、同梱される .app の形がどう変わるかを実測すること。動作の確認には dev リリースを 1 回回す必要がある。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 ターゲットの依存と外部パッケージの pin が 1 か所にだけ書かれている
- [ ] #2 リリースされる .app が、同梱の検査（check-app-rpath-frameworks.sh / check-app-universal.sh）と公証を通る
<!-- AC:END -->
