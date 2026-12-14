---
id: TASK-948.2
title: バージョン番号の情報源を project.yml の MARKETING_VERSION だけにする
status: Done
assignee: []
created_date: '2026-12-12T01:32:25Z'
updated_date: '2026-12-14T02:28:35Z'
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
- [x] #1 バージョン番号の情報源が 1 つになり、一致を照合するテストが不要になる
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
AC2（版数の情報源）2026-12-14
- AppVersion.fallback の消費者を確認した。製品では Info.plist の無い SPM 単体ビルドの --version と About にしか出ない。isPrerelease を製品から呼ぶ箇所は無い（rg 'AppVersion\.' で確認）。release.yml は MARKETING_VERSION を xcodebuild に注入するだけで、fallback を読まない
- そこで fallback を版数ではない印 "0.0.0-unbundled" に変えた。版数の情報源は project.yml の MARKETING_VERSION だけになる。照合テスト projectYmlMarketingVersionMatchesAppVersionConstant、bump.sh の AppVersion.swift の書き換えと照合テストの実行を削除した
- 検証: AppVersionTests・BefoldCLICommandTests・BefoldCLIIntegrationTests が通過。swift run befold-cli --version は 0.0.0-unbundled を名乗る
- docs/dev/rules/product-code.md の実例の記述を更新した（照合の方法の例から MARKETING_VERSION を外し、二重定義を解消した旨を追記）

AC1・AC3 の規模の実測（2026-12-14、着手前に方針を確認する）
AC3（CLI を viewer のリソースと JS ブリッジから切り離す）
- CLI が BefoldKit から使う型: CLIRequest/CLIRequestWire/CLIOpenOptions、AppBundle、AppVersion、BookmarkStore、SettingsMigration、FileReading、SupportedFileResolver、FileType、RejectReason、ViewerLoadPipeline（--check）。rg で BefoldKit の public シンボル 262 個を CLI のソースと突き合わせた
- --check が使う ViewerLoadPipeline は XSLStylesheetResolver → JapaneseLawStylesheet を通り、リソースの japanese-law.xsl を読む。CLI は現状、リソースの 1 つに実際に依存している。切り離すには、--check でスタイルシートの解決をしない形にするか、パイプラインからこの段を外へ出す必要がある
- ブリッジとリソースを別モジュールへ出す場合、ViewerBridge を参照するファイルは BefoldKit の外に 19 個、RendererFeatures は 10 個、ViewerBridgeMessage は 12 個ある。新しい framework を作るので、project.yml、Contents/Frameworks への同梱、appex の rpath、check-befoldkit-platform-free.sh、文書も変わる
AC1（依存と pin を 1 か所に）
- 一本化の候補は、project.yml がローカルの Package.swift をパッケージとして読む形。ただし SPM の library product は既定で静的リンクなので、いまの同梱の形（BefoldKit・BefoldPDFProbe・BefoldRenderKit の動的 framework を Contents/Frameworks に置き、appex が rpath で共有する形）が変わる。release.yml の check-app-rpath-frameworks.sh、Sparkle の再署名、appex の LD_RUNPATH_SEARCH_PATHS、CGitShim のヘッダ検索パスの回避策がこの形を前提にしている。リリースの経路を作り直すことになり、確かめるには dev リリースを 1 回回す必要がある

2026-12-14 利用者の判断で、AC1（依存と pin の一本化）を TASK-954、AC3（CLI の切り離し）を TASK-955 に分け、このタスクは AC2 だけで閉じる。TASK-955 は TASK-954 に依存させた（同梱の形が変わる前にモジュールを分けると二度手間になるため）。native-app-design.md への反映は不要（モジュール構成は変えていない。版数の置き場は文書に書かれていない）
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
版数の情報源を project.yml の MARKETING_VERSION だけにした。AppVersion.fallback は SPM 単体ビルドでだけ名乗る印 0.0.0-unbundled に変え、bump.sh の二重の書き換えと一致を照合するテストを削除した。当初の AC1（依存と pin の一本化）は TASK-954 に、AC3（CLI の切り離し）は TASK-955 に分けた。
<!-- SECTION:FINAL_SUMMARY:END -->
