---
id: TASK-955
title: CLI を viewer のリソースと JS ブリッジを含むモジュールから切り離す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-14T02:28:15Z'
updated_date: '2026-12-14T07:17:56Z'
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
- [x] #1 befold-cli が viewer のリソース（viewer.html・viewer-bundle.js・mermaid.min.js など）と JS ブリッジを含むモジュールにリンクしない。--check の判定に要る japanese-law.xsl だけは核の BefoldCore に置く
- [x] #2 befold-cli --check の判定が分割の前後で変わらない
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
向き: CLI 用の小さな核 BefoldCore を切り出す（ブリッジとリソースは BefoldKit に残す）。
理由: CLI が使う型（CLIRequest・ViewerLoadPipeline ほか）の依存を辿ると BefoldKit 69 ファイル中 32 で閉じ、ブリッジのファイルを 1 つも含まない。BefoldKit が @_exported import BefoldCore で再公開すれば、本体・RenderKit・appex・テストの import は変えずに済む。逆向き（ブリッジとリソースを外へ出す）は Resources/ を参照するスクリプト・esbuild 出力・文書と、BefoldKit 外の約 40 ファイルの import が動き、Localizable.xcstrings も 2 つに割れる。
1. AC2 の固定: 隣に XSL の無い法令標準XMLが同梱 XSL で .full になるテストを先に足す（済。分岐を切ると落ちることを実測）。--check の出力を 10 ケースで保存（.tmp/check-before.txt）
2. BefoldCore（動的 framework）を Package.swift と project.yml に足し、閉包のファイルを git mv。japanese-law.xsl は --check の判定（全量読み込みへの切り替え）に要るため BefoldCore のリソースへ移す。RejectReason.localizedMessage は BefoldKit 側の extension に残し、Localizable.xcstrings は割らない
3. BefoldCLI は BefoldCore だけに依存させ、import を差し替える
4. AC1 の担保: BuildManifests で befold-cli の推移的依存に BefoldKit が無いことをテストし、Release 成果物の otool -L でも確かめる
5. 検査スクリプト（platform-free・setting-keys・no-detached-blocking）と文書の引用パスを新しい置き場へ追随させる
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-14 TASK-954 は、宣言を 2 か所に残して照合テストで落とす形で完了した。同梱の形（BefoldKit・BefoldPDFProbe・BefoldRenderKit を動的 framework として Contents/Frameworks に置く形）は変わっていない。新しい framework を作るなら、project.yml の framework ターゲットと Package.swift の target を両方に足し、依存を一致させる（PackageProjectDependencyParityTests が見る）

2026-12-14 実装
- 向き: CLI 用の核 BefoldCore（動的 framework、com.degino.befold.core）を切り出した。CLI が使う型の閉包は BefoldKit 69 ファイル中 32（+ StringChunkReader の extension 2 本）で、ブリッジを 1 つも含まなかった。BefoldKit が @_exported import BefoldCore で再公開するので、本体・RenderKit・appex・テストの import は変えていない。テストで直したのは BefoldCore の internal を触る 4 ファイルへの @testable import BefoldCore だけ
- 単純化の検討: 逆向き（ブリッジとリソースを外へ）は Resources/ を参照するスクリプト・esbuild 出力と BefoldKit 外の約 40 ファイルの import が動き、Localizable.xcstrings も割れるため採らなかった。RejectReason.localizedMessage を BefoldKit 側の extension に残し、xcstrings は割っていない
- japanese-law.xsl は BefoldCore のリソースへ移した。CLI で解決しない形にすると、法令標準XMLの全量読み込みへの切り替え（needsWholeDocument）が変わり AC2 を破るため
- 担保: CLIDependencyIsolationTests（Package.swift と project.yml の両方で befold-cli の推移的依存に BefoldKit が無い。BefoldCLI に BefoldKit を戻すと落ちることを実測）。ViewerLoadPipelineXMLTests に、隣に XSL の無い法令標準XMLが .full になるテストを追加（法令 XSL の分岐を切ると落ちることを実測）
- 実測: --check の出力 10 ケース（md・NUL 入り・壊れた PDF・法令 XML・普通の XML・25MB の mmd・未知の拡張子・フォルダー・壊れた symlink・存在しないパス）が分割前と同一（SPM の befold-cli と、Xcode Debug の .app 同梱 CLI の両方）。Release の befold-cli の otool -L は BefoldCore と BefoldPDFProbe だけ。check-app-rpath-frameworks / check-app-universal（12 Mach-O）通過。.app は 26 MB で変わらず
- テスト: befoldTests 1997・befoldCLITests 82（Integration 込み）・befoldWebKitTests 4・befoldPDFTests 90 が通過。xcodebuild build-for-testing 成功。site の vitest 443 件通過（FileType.swift の読み先を BefoldCore へ）。swiftlint は main との差分 0
- 検査スクリプト: check-befoldkit-platform-free.sh が BefoldCore も見る。check-setting-keys.sh の走査対象と宣言ファイルのパスを BefoldCore へ
- 文書: native-app-design.md（構成の段落・依存方向・モジュールツリー・表の置き場）、.claude/CLAUDE.md の表、cli-launch.md・viewer-rendering-dataflow.md・rules/userdefaults.md の引用パスを更新
- ローカルの Release（ad-hoc 署名 + Hardened Runtime）は dyld の Team ID 検証で起動しない。これは分割前の BefoldKit でも同じで、既知の制約

2026-12-14 /review-design（実装後に実施。着手前に回すべきところを飛ばした）
1 判定の真実の源: 新しい述語なし。2 不変条件: platform-free は BefoldCore にも広げた（スクリプト）。CLI が BefoldKit に依存しないという新しい不変条件は CLIDependencyIsolationTests が両マニフェストで見る（Package.swift・project.yml の双方で BefoldKit を戻すと落ちることを実測）。3 消費経路: 移した型の利用側は再公開で通る。BefoldCore を使う全ターゲットに明示の依存を足した。ディレクトリを列挙する兄弟（check-setting-keys の SOURCES、platform-free、.swiftlint.yml の独自ルール 2 本、site の vitest、site.yml の paths）も BefoldCore へ広げた。4 表示: 新しい状態なし。5 順序: Xcode ビルドの Bundle(for:) で japanese-law.xsl が BefoldCore.framework/Resources にあることを確認。6 高頻度経路: 変化なし。7 測るもの: テストはマニフェストを見る。成果物（otool -L）は手で 1 回確かめただけで自動化していない。8 N/A。9 N/A。10 型グループ: 型・stored property は増やしていない。RejectReason は BefoldCore と BefoldKit の extension に分かれるが check-type-group-size --check は通過
追補: befoldTests を Integration 込みで実行し 2105 件通過（CLICheckCommandIntegrationTests を含む）。ローカル Release の dyld エラーは分割前の状態では再測しておらず、メモリ local-release-build-needs-developer-id の既知の制約に基づく判断
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
BefoldKit から CLI 用の核 BefoldCore を切り出し、befold-cli を viewer のリソースと JS ブリッジから切り離した。BefoldKit は @_exported import で BefoldCore を再公開するので、CLI 以外の import は変わらない。CLIDependencyIsolationTests がマニフェストの依存を見て、CLI が BefoldKit に戻ると落ちる。--check の出力は 10 ケースで分割前と同一。Release の befold-cli は BefoldCore と BefoldPDFProbe にだけリンクする
<!-- SECTION:FINAL_SUMMARY:END -->
