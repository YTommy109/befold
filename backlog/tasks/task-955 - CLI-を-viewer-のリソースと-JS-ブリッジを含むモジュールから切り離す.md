---
id: TASK-955
title: CLI を viewer のリソースと JS ブリッジを含むモジュールから切り離す
status: To Do
assignee: []
created_date: '2026-12-14T02:28:15Z'
updated_date: '2026-12-14T04:15:56Z'
labels:
  - refactor
  - design-audit
dependencies:
  - TASK-954
priority: low
type: task
ordinal: 901000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-948.2 から分けた（AC3）。BefoldKit には、3 つのホストが共有する核（FileType / ViewerLoadPipeline）、JS ブリッジの契約（ViewerBridge・ViewerBridgeMessage・ViewerFindBridge など）、viewer のリソース（viewer.html・viewer-bundle.js・mermaid.min.js など）、CLI のワイヤ型（CLIRequest）、本体だけが使う純ロジックが同居している。befold-cli はそのすべてにリンクしている。

実測（2026-12-14）:
- CLI が BefoldKit から使う型は CLIRequest/CLIRequestWire/CLIOpenOptions、AppBundle、AppVersion、BookmarkStore、SettingsMigration、FileReading、SupportedFileResolver、FileType、RejectReason、ViewerLoadPipeline（--check）
- --check が使う ViewerLoadPipeline は XSLStylesheetResolver から JapaneseLawStylesheet を経て、リソースの japanese-law.xsl を読む。切り離すには、この段をパイプラインの外へ出すか、CLI では解決しない形にする
- ブリッジを別のモジュールへ出すと、BefoldKit の外で ViewerBridge を参照する 19 ファイル、ViewerBridgeMessage の 12、RendererFeatures の 10 などに import が要る。新しい framework を作るなら project.yml、Contents/Frameworks への同梱、appex の rpath、scripts/check-befoldkit-platform-free.sh、docs/dev/native-app-design.md も変わる

向き（ブリッジとリソースを外へ出すか、CLI 用の小さな核を切り出すか）は、動かすファイルの少ないほうを選ぶ。TASK-954 で同梱の形が変わるなら、その後に着手したほうが手戻りが少ない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 befold-cli が viewer のリソースと JS ブリッジを含むモジュールにリンクしない
- [ ] #2 befold-cli --check の判定が分割の前後で変わらない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-14 TASK-954 は、宣言を 2 か所に残して照合テストで落とす形で完了した。同梱の形（BefoldKit・BefoldPDFProbe・BefoldRenderKit を動的 framework として Contents/Frameworks に置く形）は変わっていない。新しい framework を作るなら、project.yml の framework ターゲットと Package.swift の target を両方に足し、依存を一致させる（PackageProjectDependencyParityTests が見る）
<!-- SECTION:NOTES:END -->
