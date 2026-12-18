---
id: TASK-948.3
title: 単体テストと実 WebKit・PDFKit を使う統合テストを別ターゲットに分ける
status: Done
assignee: []
created_date: '2026-12-12T01:32:27Z'
updated_date: '2026-12-14T02:10:54Z'
labels:
  - test
  - design-audit
dependencies: []
parent_task_id: TASK-948
priority: medium
type: task
ordinal: 878000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
befoldTests は 350 ファイル・約 46,600 行・約 2,150 件（2026-12-12 時点）で、純粋ロジックのテストと、実 WKWebView（37 ファイル）・PDFView（17 ファイル）を使う統合テストが 1 つのターゲットに同居している。症状が出るたびに、CLI の分離（TASK-664）、PDF の分離（TASK-907、`--skip PDF` / `--filter PDF` と命名規約・`PDFTestIsolationGuardTests`）、watchdog、strict プールのレッグを足してきた。TASK-607（並列実行で MainActor が詰まり didFinish が遅れる）は未解決。CLAUDE.md のテスト規約は「WebView/GUI 層は自動テスト対象外」と書いているが、実態と合っていない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 実 WKWebView を作るテストは befoldWebKitTests、実 PDFView を作るテストは befoldPDFTests にあり、befoldTests（単体）には残っていない。CI ではこの 2 つと単体・CLI がそれぞれ別のプロセスで実行される
- [x] #2 PDF を名前に含めるという命名規約と、名前で判定する PDFTestIsolationGuardTests が取り除かれ、CI の --skip PDF / --filter PDF がターゲット名での指定に置き換わっている
- [x] #3 CLAUDE.md のテスト規約が実態に合わせて更新されている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
前提（実測・コード参照）
- swift test の --filter / --skip はテスト ID（モジュール名.スイート/関数）に一致する正規表現。ターゲット名で選べる（ci.yml の --filter befoldCLITests が実例）
- SPM の通常ターゲットは実行ファイルターゲット（befold）に依存できない。テストターゲットどうしも依存できない。共有できる補助はライブラリターゲット（BefoldTestSupport）に置くしかない
- TASK-907: PDFView の Vision 解析が libdispatch のワーカー 64 本を使い切ると、同じプロセスの実 WKWebView のロードが止まる（空のキャッシュで同居 5/6 ハング、分離 0/6）。PDF と WebKit は別プロセスに保つ必要がある
- DNC の実配送テストは befoldCLITests にあり、既に別ターゲット・別プロセス（TASK-664）。今回は動かさない

構成
1. befoldWebKitTests（新規）: 依存は BefoldKit / BefoldRenderKit / BefoldTestSupport だけで、befold に依存しない。PDFView（ZoomingPDFView は befold にある）をこのターゲットから作れない構造にする
   - 移すもの: DocumentReloadIntegrationTests, ViewerRendererContentUpdateIntegrationTests, ViewerRendererOneShotIntegrationTests, ViewerCanvasPixelTests, DocumentReloadTests, SurfaceNavigationPolicyTests の WebKitSurfaceEventBridgeMappingTests と SurfaceNavigationStubs, RenderSurfaceDispatchTests の SurfaceConstructionOrderTests, SurfaceSettingsReloadTests の makingSurfaceSeedsLiveSettings
2. befoldPDFTests（新規）: 依存は befold ほか。実 PDFView を作るテストを移す（PDF*Tests の該当部分、DocumentSurfaceLazyWebViewTests の PDF の窓のテスト）。ViewerWindowControllerIntegrationTests.defaultContentPathBuildsWindow は実ビューを作るかをトラップで確かめてから置き場を決める
3. 混在ファイルは分割し、純粋なテストは befoldTests に残す
4. 補助: InMemoryFileReader と SlowFileReader を BefoldTestSupport へ移して public にする（BefoldTestSupport に BefoldKit の依存を足す。BefoldKit はプラットフォーム非依存で、GUI を持ち込まない方針は保てる）。yieldMainActor も移す。makeWebView は呼び出し側で WebKitRenderSurface.make を直接呼ぶ。lineNumbersBinding など 1〜2 行の補助はファイル内に置く
5. Package.swift / project.yml（ターゲット・スキームの test.targets）/ 各ディレクトリの .swiftlint.yml を揃える（PackageProjectTargetParityTests が見る）。ディレクトリは befoldTests と同じ深さに置き、#filePath の相対計算を保つ
6. PDFTestIsolationGuardTests を削除する。代わりの担保: (a) WebKit 側は依存の構造で PDFView を作れない (b) befoldTests に実ビューを作る呼び出し（WKWebView( / WebKitRenderSurface.make / OneShotRenderer( / ZoomingPDFView( / PDFPreviewView( / PDFView( / DocumentSurfaceStack をホストするもの）が無いことを、befoldTests 自身のディレクトリを走査するガードで見る。間接生成は文字列で拾えないので、移動後に ViewerWebViewFactory.makeWebView と ZoomingPDFView.init に一時トラップを入れて befoldTests を全件回し、0 回であることを実測で確かめる
7. CI（build-and-test と thread-sanitizer）: --skip PDF / --filter PDF をやめ、'^befoldTests\.' / '^befoldWebKitTests\.' / '^befoldPDFTests\.' / befoldCLITests の 4 プロセスにする。別ジョブにはしない（ランナーとビルドが 1 本増え、同じジョブの別プロセスで TASK-907 の分離は満たせる）
8. 文書: .claude/CLAUDE.md のテスト規約、finish-task スキルのテストコマンド、docs/dev の該当箇所を更新する
9. 検証: 修正前後のテスト件数の合計が一致すること、各ターゲットが単独で通ること、トラップの実測、xcodebuild build-for-testing（CI の xcode-build は build だけで、project.yml のテストターゲットの壊れを捕まえないため手元で回す）

/review-design の結果（2026-12-14）
- 項目1（判定の源）: 分離はテスト名ではなく所属ターゲットという事実で決まる。ガードの文字列走査は間接生成を拾えないので、トラップでの実測を 1 回行って補う
- 項目2（不変条件）: BefoldTestSupport は Foundation + Testing だけという方針を、プラットフォーム非依存の BefoldKit まで広げる。Package.swift のコメントと docs/dev/rules/testing.md を直す
- 項目3（消費側の全列挙）: --skip PDF / --filter PDF を使っている箇所は ci.yml の 2 ジョブだけではない。.claude/settings.json の編集後フック（swift test --skip Integration --skip FileWatcherTests --skip PDF）、.claude/agents/flaky-test-investigator.md、.claude/commands/finish-task.md、docs/dev/rules/testing.md の「Unit / Integration の分離」節も直す。#filePath で befoldTests を走査するガード（ViewerContentViewStoreIsolationTests ほか）は、移した後のファイルが走査の外へ出ないかを移動後に rg で確かめる
- 項目4・6・8: 該当しない（UI 表示・高頻度経路・非同期の表示状態を変えない。変わるのはテストの置き場と CI の実行単位だけ）
- 項目5（順序）: SPM は macOS で全テストターゲットを 1 つの xctest バンドルにまとめるので、手元の素の swift test は今と同じく 1 プロセスで全部を回す。分離は CI の --filter による。手元で分けたいときのコマンドを CLAUDE.md に書く
- 項目7（測るもの）: '^befoldTests\.' のような正規表現がテスト ID に一致することを swift test list で確かめる。4 プロセスの件数の合計が全件と一致することも確かめる
- 項目9（担保）: WebKit 側から PDFView を作れないのは依存の構造で守る。逆向き（befoldPDFTests に実 WebView のロードを待つテストが入る）は構造で防げないので、ガードは befoldTests ではすべての実ビューの生成を、befoldPDFTests では WebKit の生成（WKWebView( / WebKitRenderSurface.make / OneShotRenderer(）を見る
- 項目10: プロダクトの型には触れない。BefoldTestSupport に InMemoryFileReader（121 行）と SlowFileReader が増えるだけ
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
起票時の記述の訂正（2026-12-14 調査）: TASK-607 は実 WebView 依存を外して解決済み（Done）。実 WKWebView を作るテストは 37 ファイルではなく 11 ファイル（うち 9 ファイルは一部のテストだけ）、実 PDFView は 11 ファイル。befoldTests に Distributed Notification を使うテストは無く、実配送のテストは befoldCLITests（CLIRequestWireIntegrationTests / DistributedAckWaiterIntegrationTests）にある。befoldCLITests は TASK-664 で既に別ターゲット・別プロセスになっている。

実装（2026-12-14）
- befoldWebKitTests（依存: BefoldKit / BefoldRenderKit / BefoldTestSupport）と befoldPDFTests（依存: befold ほか）を新設。WebKit 側は befold に依存しないので ZoomingPDFView を参照できない（コンパイルで守る）
- 移したもの: WebKit 側 6 ファイル（DocumentReloadIntegration / ContentUpdateIntegration / OneShotIntegration / ViewerCanvasPixel と、分割した SurfaceConstructionOrderTests / SurfaceSettingsSeedTests）、PDF 側 13 ファイル（PDF*Tests 10 本、DocumentSurfaceLazyWebViewTests、ViewerWindowDefaultContentTests）
- 計画からの変更: SurfaceNavigationPolicyTests と DocumentReloadTests は befoldTests に戻した。デリゲートの引数として WKWebView() を渡すだけでロードしないので TASK-907 の形にならず、stubs（ViewerRendererMessageStubs）を単体と共有している。ガードは「ロードさせる式」を見て WKWebView() を許す
- 例外 1 件: PDFRotationLiveValueTests（窓のフィクスチャ = befold 依存の補助が要るため befoldTests に残す。単体のプロセスは実 WebView をロードしないので害は無い）。RealViewPlacementGuardTests が名指しで許す
- 補助の移動: InMemoryFileReader / SlowFileReader / yieldMainActor を BefoldTestSupport へ（public 化、BefoldTestSupport に BefoldKit 依存）。ViewerRendererMessageStubs.makeWebView は唯一の利用側へ移して削除
- 担保: RealViewPlacementGuardTests（befoldTests に実ビューの生成もロードも無い / befoldPDFTests に WebView のロードが無い / 走査が空振りしていない）。PackageProjectTargetParityTests に「すべてのテストターゲットが ci.yml の 2 ジョブとスキームの test.targets にある」を追加（新ターゲットを足して CI に書き忘れると黙って走らない形を落とす）

実測
- 一時の罠（ViewerWebViewFactory.makeWebView と ZoomingPDFView.init でスタックを出力）で各ターゲットを単独実行: befoldTests は WebView 0 / PDFView 1（例外の PDFRotationLiveValueTests）、befoldWebKitTests は WebView 7 / PDFView 0、befoldPDFTests は WebView 1（ViewerWindowDefaultContentTests。ロードを待たない）/ PDFView 86。初回の罠で defaultContentPathBuildsWindow が単体に WebView と PDFView を 1 つずつ作っていたのを見つけて befoldPDFTests へ移した
- swift test list の前後比較: 全テスト関数が残り、差分は移動・改名とガードの差し替えだけ（befoldTests 2196 → 2100、befoldWebKitTests 8、befoldPDFTests 90、befoldCLITests 83）
- 4 プロセスでの実行: 2101 件（既知の issue 1）/ 8 / 90 / 83 すべて成功
- ガードの空振り確認: befoldTests に ZoomingPDFView( を、befoldPDFTests に OneShotRenderer( を含む一時ファイルを置くと 2 件失敗。ci.yml から webkit の TSan 行を消すと parity テストが失敗
- xcodebuild build-for-testing（新しい derivedData）成功。手元の .build/xcode では befoldCLITests がリンクに失敗したが、BefoldCLI が再コンパイルされていない古いキャッシュが原因で、新しい derivedData と origin/main の両方で成功することを確かめた
- swiftlint: origin/main との差分は InMemoryFileReader の既存警告 1 件が移動に伴ってパスを変えただけ。型グループの行数検査は通過
- responsibility-reviewer は起動しない（プロダクトの型・stored property・注入クロージャを増やしていない。テストの置き場と補助の移動だけ）
- native-app-design.md のモジュールツリーとテスト方針、docs/dev/rules/testing.md、.claude/CLAUDE.md、finish-task、flaky-test-investigator、.claude/settings.json の編集後フックを更新
- 未測定: 空のユーザーキャッシュでの 4 プロセス構成のハング率（TASK-907 の 3 プロセス構成で 0/6 だった PDF と WebKit の分離は保っている）。CI の実行で確かめる
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
実 WKWebView にロードさせるテストを befoldWebKitTests、実 PDFView を作るテストを befoldPDFTests に移し、CI はテストターゲットごとに別プロセスで回すようにした。WebKit 側は befold に依存しないので PDFView を作れない。名前に PDF を含める規約と PDFTestIsolationGuardTests を取り除き、置き場を見る RealViewPlacementGuardTests と、テストターゲットが CI とスキームに漏れなく載っていることを見るテストに置き換えた。一時の罠で単体のプロセスが実 WebView を作らないことを実測した（例外 1 件は窓のフィクスチャを要る PDF の回転テスト）。
<!-- SECTION:FINAL_SUMMARY:END -->
