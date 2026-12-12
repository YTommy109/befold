---
id: TASK-948.2
title: ターゲット構成と依存の宣言を SPM に一本化し、Xcode プロジェクトを薄い殻にする
status: To Do
assignee: []
created_date: '2026-12-12T01:32:25Z'
labels:
  - refactor
  - design-audit
dependencies: []
documentation:
  - docs/adr/0001-keep-appkit-app-lifecycle.md
  - docs/adr/0009-render-pdf-with-pdfkit.md
parent_task_id: TASK-948
priority: low
type: task
ordinal: 877000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ターゲットの依存と libgit2 1.9.2 の pin が `Package.swift` と `project.yml` の両方に手で書かれ、コメントで同期を申し送っている。バージョン番号も `MARKETING_VERSION`（project.yml）と `AppVersion.fallback` に二重にあり、`bump.sh` が両方を書き換え、テストで一致を照合している。`scripts/check-app-no-cli-dependency.sh` は Package.swift と project.yml を別々に検査しており、二重管理を検査で埋めている。

BefoldKit には、3 つのホストが共有する核（`FileType` / `ViewerLoadPipeline`）、JS ブリッジの契約、viewer のリソース、CLI のワイヤ型（`CLIRequest`）、本体だけが使う純ロジック（`QuickOpenCandidates`、`FuzzyMatcher`、`BookmarkLibrary` など）の 5 種類が同居し、CLI が viewer.html とブリッジを持つモジュールにリンクしている。分割の境界を見直すなら、この作業で一緒に行う。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 ターゲットの依存と外部パッケージの pin が 1 か所にだけ書かれている
- [ ] #2 バージョン番号の情報源が 1 つになり、一致を照合するテストが不要になる
- [ ] #3 CLI が viewer のリソースと JS ブリッジを含むモジュールにリンクしない
<!-- AC:END -->
