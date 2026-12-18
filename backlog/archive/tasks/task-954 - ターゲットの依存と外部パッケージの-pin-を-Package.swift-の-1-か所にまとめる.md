---
id: TASK-954
title: ターゲットの依存と外部パッケージの pin を Package.swift の 1 か所にまとめる
status: Done
assignee: []
created_date: '2026-12-14T02:28:04Z'
updated_date: '2026-12-14T04:14:14Z'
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
- [x] #1 ターゲットの依存と外部パッケージの版の指定が Package.swift と project.yml で食い違うと、テスト（CI）が落ちる
- [x] #2 1 か所へまとめなかった理由が、宣言の横と Notes に残っている
- [x] #3 照合テストで担保される二重の検査（check-app-no-cli-dependency.sh の project.yml 側）を外している
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
利用者と決めた方針（2026-12-14）: 宣言は 2 か所のまま、ずれを照合テストで落とす。
理由（試作の実測、Notes 参照）
- 本体 befold は SPM では実行ファイルのターゲットなので、Xcode の app target として残るしかない。その直接の依存と Sparkle の指定は project.yml に残り、1 か所にはならない
- 静的にリンクすると .app が 26 MB から 35 MB に増え、-skipPackagePluginValidation が要る。動的な product はリンクの順序で組めなかった
実装
1. befoldTests/BuildManifests.swift: Package.swift と project.yml から、ターゲットの依存と外部パッケージの指定を読む（テスト用の素朴な読み取り）
2. befoldTests/PackageProjectDependencyParityTests.swift: 依存の一致と、版の指定の一致を見る。意図した差は befoldTests の CGitShim/libgit2（Xcode ではホストのアプリ経由で解決）と、SwiftLintPlugins / SwiftFormat（swift test 経路の道具）だけ
3. 両ファイルの同期を申し送るコメントを、照合テストを指す形にする
4. check-app-no-cli-dependency.sh の project.yml 側（(c)）を外す
/review-design: 状態も経路も足さないテストと検査の変更なので、規定の対象外と判断した
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
試作の実測（2026-12-14、手元は Xcode 27.2 / XcodeGen 2.44.1。CI は Xcode 26.6）
- 前提: Package.swift に products が無い。本体 befold は SPM では executable target なので、Xcode の app target がソースを自分でコンパイルするしかない。app と appex の直接の依存は project.yml に残る
- 関門 1（プラグインの検証）: ローカルパッケージの SwiftLintBuildToolPlugin を xcodebuild が拒む。-skipPackagePluginValidation が要る（ci.yml・release.yml・/run）
- products を .dynamic にした場合、同名の product と target: Xcode は app と appex が共有するターゲットを動的に作ろうとし、product と同名のため失敗する
- products を .dynamic にし、名前を *Framework に変えた場合: appex のリンクが PackageFrameworks/BefoldKitFramework より先に走り、ファイルが無いという理由で失敗する。順序を直す手立ては未調査
- products を automatic（静的）にした場合: Debug と Release のビルドが通る。release の 2 検査（check-app-rpath-frameworks / check-app-universal、Mach-O 8 個が x86_64 + arm64）も通る。Contents/Frameworks は Sparkle だけになり、BefoldKit・RenderKit のコードとリソースの束（befold_BefoldKit.bundle、mermaid.min.js を含む）が app と appex の両方に入る
- サイズ（Release、ad-hoc 署名）: 現行 26 MB → 静的 35 MB。appex は 184 KB → 7.5 MB、Resources は 0.9 → 5.3 MB、Frameworks は 10.5 → 2.8 MB
- CLI: --check の判定は、symlink 経由・直接起動のどちらも現行と同じで、落ちなかった。ただし、手元の Debug ビルドにはビルド時の絶対パスというフォールバックが残っており、Bundle.module が実際にどこから解決したかは確かめていない
- 未試験: Xcode のテストターゲット（静的な BefoldKit が befold.app とテストバンドルの両方に入ると、クラスが重複しうる）、appex を実際に起動したときのリソースの解決、Sparkle の pin（静的経路でも project.yml と Package.swift の両方に残る）

実装（2026-12-14）
- PackageProjectDependencyParityTests を追加した。手元で通過。ずれを 3 種仕込み、該当するテストが落ちることを確かめた: project.yml の libgit2 を 1.9.3 にすると版の指定のテストが落ちる。project.yml の BefoldRenderKit から BefoldPDFProbe を外すと依存のテストが落ちる。Package.swift の befold-cli に BefoldKit を足すと依存のテストが落ちる
- 照合で意図した差として残したのは 2 つ。befoldTests の CGitShim と libgit2 は Package.swift にだけある（Xcode ではテストホストのアプリから解決）。SwiftLintPlugins と SwiftFormat の版の指定も Package.swift にだけある
- check-app-no-cli-dependency.sh から project.yml の検査（(c)）を外した。self-test と本番はどちらも通過
- docs/dev/native-app-design.md の検査の記述を更新し、yomiyasu の run と verify を通した
- responsibility-reviewer は回さない（製品の型に触れていない）

xcodegen generate のあと、xcodebuild build-for-testing（スキーム befold、.tmp の derived data）が TEST BUILD SUCCEEDED。新しいテストのファイルは Xcode のテストバンドルでもコンパイルできる
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
宣言は Package.swift と project.yml の 2 か所に残し、ターゲットの依存と外部パッケージの版の指定のずれを PackageProjectDependencyParityTests で落とすようにした。1 か所へまとめる案は試作で退けた。本体は SPM では実行ファイルのターゲットなので Xcode 側に残り、静的リンクでは .app が 26 MB から 35 MB に増え、動的な product はリンクの順序で組めなかった。理由は宣言の横と Notes に残した。照合で担保されるようになった check-app-no-cli-dependency.sh の project.yml 側の検査は外した。
<!-- SECTION:FINAL_SUMMARY:END -->
