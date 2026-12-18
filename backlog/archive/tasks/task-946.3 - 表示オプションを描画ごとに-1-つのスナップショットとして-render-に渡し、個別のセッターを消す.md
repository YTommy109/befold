---
id: TASK-946.3
title: 表示オプションを描画ごとに 1 つのスナップショットとして render に渡し、個別のセッターを消す
status: Done
assignee: []
created_date: '2026-12-12T08:24:33Z'
updated_date: '2026-12-12T10:53:45Z'
labels:
  - refactor
dependencies:
  - TASK-946.2
parent_task_id: TASK-946
priority: medium
type: task
ordinal: 888000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ViewerScriptDispatcher.sendDisplayOptions が setLineNumbers / setViewMode / setDiff / setDiffLayout / _mmdSetTruncated / _mmdSetRenderDocPath / _mmdSetRestoreScroll を送信済みミラーとの差分だけ送り、最後に位置引数の render(content, type, lang) を呼ぶ。JS 側（view-options.ts、doc-path.ts、scroll.ts）は「直後に必ず render が来る」順序に頼っている。確定漏れの連鎖 TASK-320→334→336 はこの構造から出た。追記（appendChunk）の経路は性能上必要なので残す（docs/dev/markdown-append-performance.md）。JS の描画完了を待ってミラーを確定する「完了応答」は、2026-12-12 にユーザーと相談して範囲外とした。TASK-946 の分割の 3 つ目（AC #1・#5 を担う）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 本文以外の表示オプションは描画のたびに 1 つのスナップショットとして render と同じ呼び出しで渡され、個別のセッターの送信順に依存しない
- [x] #2 JS の setLineNumbers / setViewMode / setDiff / setDiffLayout と、render 直前に送るセッターが消える
- [x] #3 QuickLook の 1 回描画も同じスナップショットの形で描画する
- [x] #4 docs/dev/viewer-rendering-dataflow.md が 946.1〜946.3 の新しい経路に合わせて更新されている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針: 描画のたびに表示オプションを 1 つの値（BefoldKit の ViewerRenderOptions: mode / lineNumbers / diff / diffLayout / truncation / docPath / restoreScroll?）として render の第 4 引数で渡す。JS の render は冒頭でこれを適用してから描く。追記は appendChunk の第 4 引数で truncation を渡す。
- Swift: ViewerScriptDispatcher.sendDisplayOptions を消し、applyRender は render 1 本を送ってミラーを確定する。ミラーは「描き直すか」の判定（needsRender / canConsumePendingAppend）にだけ使う。render は lang の有無にかかわらず 4 引数で呼ぶ（lang が無ければ null）。OneShot（QuickLook）も同じ形で渡す（既定値: rendered・行番号なし・差分なし・docPath null）。
- 消すもの: JS の setViewMode / setLineNumbers / setDiff / setDiffLayout / _mmdSetRenderDocPath / _mmdSetRestoreScroll と、Swift の lineNumbersScript / viewModeScript / renderDocPathScript / restoreScrollPositionScript / truncatedScript / ViewerDiffBridge.textScript / layoutScript / TruncationState.script。
- _mmdSetTruncated は外部の入口から内部関数に変える（バナー・検索・ジャンプ・行の表示へ即時に反映する副作用があるため）。render から適用するときは前回と同じ値なら何もしない（JS 内の記録で比べる。これまで Swift は変わったときだけ送っていたので、毎回適用すると行の表示の試行が描画前の DOM で走る）。追記からは従来どおり毎回適用する。
- 内部再描画（_mmdRerenderCurrent）は第 4 引数なしで呼び、いまの状態のまま描く（予告なしの扱いを保つ）。
- JS のテストはセッターの呼び出しを内部オブジェクト（_mmdViewOptions.setMode など）へ置き換え、新しい形はスナップショットを渡すテストで確かめる。

設計レビュー（/review-design）:
1 判定の真実の源: Swift 側の「変わったか」判定（送るかどうか）を無くす。描き直すかの判定はミラー全体比較のまま。JS 側の truncation の比較は JS 自身の直近の適用値で行い、境界をまたぐミラーに頼らない。
2 不変条件: 「送信とミラー確定を await 無しの一続きに」（TASK-334/336）は render 1 本と確定の 2 行になり、破りようが減る。_mmdModeSwitch は JS の setMode が実際に変わったときだけ立てる既存の判定を使う。
3 消費経路: render を呼ぶのは Swift の dispatcher・OneShot と、JS の内部再描画の 3 つ。appendChunk は dispatcher だけ。全部を新しい形にする。セッター名を参照する契約テスト（ViewerBridgeContractTests・ViewerBridgeTests・DiffDisplayPreferenceTests）も書き換える。
4 表示: 新しい状態は無い。
5 順序: JS 内の適用順は従来の送信順と同じ（行番号→モード→差分→truncation→文書パス予告→復元位置→render 本体）。
6 高頻度: 差分の全文を描画のたびに送る。従来も差分が変わったときは全文を送っていた。同じ差分のまま再描画するときに増えるが、再描画そのものが本文全量を送っており、差分はその一部の大きさに収まる。
7 測るもの: Swift のテストは送ったスクリプトの文字列を測る。JS のテストはスナップショットを渡した render の結果（DOM・モード）を測る。
8 世代: _mmdLatestRender・contentUpdateGeneration は変えない。
9 粒度: 該当なし（共有する値は無い）。
10 行数: ViewerScriptDispatcher 160 → 減る。ViewerBridge は builder が消えて減る。render.ts 400 行程度（JS は型グループ検査の対象外）。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装結果:
- Swift: BefoldKit/ViewerRenderOptions（mode / lineNumbers / diff / diffLayout / truncation / docPath / restoreScroll）を新設。ViewerBridge.renderScript / awaitRenderScript は options を必須引数にし、render(content, type, lang|null, options) を組む。appendChunkScript は truncation を第 4 引数に載せる。ViewerScriptDispatcher.sendDisplayOptions を削除し、applyRender は render 1 本 + recordRendered になった。空チャンク（読込エラー）でも appendChunk を送り、JS は読み込み状態だけ反映する。OneShotRenderer（QuickLook）も同じ形（options は必須引数なので渡し忘れはコンパイルエラーになる）。
- 削除: ViewerBridge.viewModeScript / lineNumbersScript / truncatedScript / renderDocPathScript / restoreScrollPositionScript、ViewerDiffBridge.textScript / layoutScript、TruncationState.script（→ snapshot）、FileType 版の renderScript / awaitRenderScript（呼び手が無くなった）。JS の setViewMode / setLineNumbers / setDiff / setDiffLayout / _mmdSetRenderDocPath / _mmdSetRestoreScroll。_mmdSetTruncated は内部関数として残る（Swift からは呼ばない）。
- JS: render-options.ts が options を既存の持ち主（_mmdViewOptions / _mmdApplyTruncation / _mmdDocPath / _mmdScroll）へ書き込む。render の truncation は前回と同じなら反映し直さない（以前 Swift が差分だけ送っていた振る舞いを JS 側の記録で保つ）。render.ts が 400 行上限を超えたため renderShape を render-shape.ts へ分けた。
- テスト: viewer-render-options.test.ts（4 件）、ViewerBridgeContractTests.renderOptionKeysAreReadInJS（Swift が JSON に載せるキー名を JS が options.<key> で読むこと・旧セッターが無いこと）、RenderSurfaceDispatchTests 2 件（render 1 本に載る・同値でも省かない）。JS テストの旧セッター呼び出し 113 箇所は内部の持ち主へ機械的に置換。scripts/webview-smoke.swift と benchmark 2 本も同様。
- 戻すと落ちる実測: render-options の適用を無効化 → JS 3 件失敗。truncation の同値判定を外す → 1 件失敗。追記の truncation 反映を外す → 2 件失敗。JS のキー名を showLineNumbers に変え setViewMode を戻す → 契約テスト 2 issue。dispatcher で render 前に setLineNumbers を別送 → RenderSurfaceDispatchTests 2 件失敗。
- 検証: jest 30 suites 826 passed。swift test（PDF 除外）2055 passed（既知 1）+ 83 passed、PDF 103 passed。xcodebuild 成功。webview-smoke PASS。swiftlint 新規 0（ViewerScriptDispatcher の既存 opening_brace 1 件が解消）。型グループ: ViewerBridge 295 / ViewerScriptDispatcher 122 / OneShotRenderer 239 / ViewerRenderOptions 50。
- 文書: viewer-rendering-dataflow.md（呼び出し連鎖・シーケンス図・追記経路・新節「表示オプションの渡し方」・ViewerBridge 節）、native-app-design.md（モジュールツリーに ViewerRenderOptions、ViewerDiffBridge の説明）、cli-launch.md（末尾到達の通知の届き方）を更新。

責務レビュー（responsibility-reviewer）: High なし。対応 — M1: 役割を失った ViewerDiffBridge を削除し、レイアウトをトップレベルの ViewerDiffLayout（BefoldKit/ViewerDiffLayout.swift、rawValue 不変なので保存値に影響なし）へ移した。ViewerBridge / ViewerCsvBridge の doc、product-code.md / viewer-ui.md / native-app-design.md の参照も直した。M2(a): ViewerRenderOptions.Truncation の init に非切り詰め時の lineCount=0 正規化を入れた（TruncationState と同じ規則）。L2: render-options.ts / render-shape.ts の冒頭を関心の言葉に書き換えた。L1（lang の正規化を adopt* から出す）は render() が複雑度 15・行数 100 の上限を超えたため見送り、理由を render-options.ts のコメントに残した。L3 は任意のため据え置き。修正後に jest 826 / swift test 2055+83+PDF 103 / xcodebuild / webview-smoke / swiftlint 新規 0 / markdownlint・doc-citations・doc-symbols を再確認。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
表示オプション（モード・行番号・差分・段階読み込みの状態・文書パス・復元位置）を ViewerRenderOptions にまとめ、描画のたびに render() の第 4 引数で渡す形にした。追記は appendChunk() の第 4 引数で読み込み状態を渡す。Swift の個別セッターの組み立て（viewModeScript ほか 5 関数と ViewerDiffBridge の 2 関数）と、送信済みミラーとの差分で送る sendDisplayOptions を消し、JS の setViewMode / setLineNumbers / setDiff / setDiffLayout / _mmdSetRenderDocPath / _mmdSetRestoreScroll も消した。QuickLook の 1 回描画も同じ形で渡す。ミラーは「描き直すか」の判定にだけ使う。キー名の一致と旧セッターが残っていないことは契約テストで守る。viewer-rendering-dataflow.md ほかの文書を新しい経路に合わせた。
<!-- SECTION:FINAL_SUMMARY:END -->
