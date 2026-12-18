---
id: TASK-947.3
title: WebView からのスクロール・倍率の通知の保存先を、パスではなく文書 ID で表す
status: Done
assignee: []
created_date: '2026-12-13T12:30:52Z'
updated_date: '2026-12-14T02:33:27Z'
labels:
  - refactor
dependencies:
  - TASK-947.2
parent_task_id: TASK-947
priority: medium
type: task
ordinal: 896000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-393 で、スクロール保存キーを実 DOM と一致させるため JS が通知にパス(docPath)を載せる形にした。そのためリネーム時に ViewerRenderer.handleRename(描画済みミラーの filePath)と JS の _mmdRenameDocPath で付け替えが要り(TASK-401)、AC#2 の「窓の生存期間だけの記憶は移行を要しない」を満たさない。描画ごとの文書 ID を JS に渡して通知で返させれば、Swift 側で文書の記録へ引ける。TASK-393 / 401 の不具合(遷移窓での誤保存、リネーム後の位置の巻き戻り)を再発させないこと。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 JS からの位置・倍率の通知は文書 ID を載せ、Swift はそれを窓内の文書の記録へ引いて保存先を決める
- [x] #2 noteRename / _mmdRenameDocPath / renameDocPath によるリネーム時の付け替えが無くなる
- [x] #3 TASK-393 / 401 の回帰テスト(jest と Swift)が通り、リネーム後の再描画で位置が巻き戻らない
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針(2026-12-13):
文書 ID = DocumentRecord.id(WindowDocuments が窓内で採番する Int。リネームで変わらない)。
1. 採番: DocumentRecord に let id を足す。WindowDocuments.record(withID:) を足す
2. 運び手: 描画へ渡す内容が ID を持つ。ViewerStore.openFile(_:documentID:) で受け取り、監視のリネーム(handleRename)では保つ。着地時に contentState.documentID へ確定(filePath と同時。着地まで古い URL が残る間も ID は同じなので、リネーム直後の描画を別文書と判定しない)。openFile の呼び手 2 か所(Assembler の初回・+FileNavigation の切替)は documents.recordCreating(for:).id を渡す
3. 描画: DocumentSurfaceStack → ViewerWebView → ViewerRenderer.updateContent に documentID を足し、RenderRequest / RenderedStateMirror に持たせる。isFileOrModeSwitch はパスではなく ID で比べる(TASK-401 の巻き戻り防止がリネームの付け替えなしで成り立つ)。ViewerRenderOptions.docPath → docID
4. JS: doc-path.ts を文書 ID の追跡に置き換え(rename を削除)。倍率の通知は {zoom, document}。land() / CSV 手動列幅 / 行への移動の照合も ID で行う(CSV はリネームで手動列幅が消えていた潜在バグも直る)
5. Swift 受信: BridgeMessageRouter が ID を delegate へ渡し(didChangeZoom:forDocument:)、窓は documents.record(withID:)?.url で ZoomStore の保存先を決める(TASK-391 / 393: 出所の文書へ保存。記録が無い = 捨てる)
6. 撤去: ViewerRenderer.handleRename / ViewerBridge.renameDocPathScript / _mmdRenameDocPath / DocumentSurfaceSyncing.noteRename とその実装・DocumentCommandController.noteRename
7. LineRevealRequest.path → documentID(presenter が recordCreating(for:).id で作る)
8. QuickLook(OneShotRenderer)は ID なし(nil)のまま
テスト: jest の doc-path / zoom / reveal / csv を ID に。Swift: リネーム後の再描画が切替扱いにならない(isFileOrModeSwitch false)・リネーム後の倍率通知が新パスへ保存される・切替直後の旧文書の倍率通知は旧文書へ保存される。修正前に落ちることを実測

助言を受けた追記:
9. 位置: スクロール位置の取得(DocumentCommandController.saveCurrentScrollPosition)は往復の前に URL を捕まえている。往復中のリネームで古いパスへ記録を作るので、DocumentRecord を捕まえ、応答時の record.url で保存する(AC#1 の位置側)
10. ID の欠落を同じ文書と見なさない: openFile の documentID は必須引数(既定値なし)。isFileOrModeSwitch は両方の ID があるときだけ ID で比べ、どちらかが nil ならパスで比べる。JS の null は「文書なし」
11. land() の挙動差: 今はリネーム後の描画が「切替」として着地する(rename が landedDocPath を書き換えないため)ので、ジャンプの先頭の目印が出直す。ID では切替にならない。jest で固定する
12. 兄弟の判定: DirectHTMLModeController の lastPath 比較はリネームで切替扱いのまま(新パスの読み込みが要るので正しい。保存倍率は ZoomStore.migrateZoom 済み)。canConsume はミラー全体の比較で、リネーム後はパスが違うので全文描画になる(再読込で contentRevision も変わるので従来どおり)
13. テストは壊れうる所で: フィクスチャでリネーム・着地後に contentState.documentID が変わらず documents.record(for: newURL)?.id と一致すること、switchFile 後も同様
14. JS の関門: jest・npm run lint・format:check・build:viewer(viewer-bundle.js を作り直してコミット。CI の check:viewer-bundle)

/review-design の結果(2026-12-13):
1 判定の源: 同じ文書かどうかは openFile(新しい文書)と監視のリネーム(同じ文書)という事実で決まる ID で判定。ID が無い(QuickLook・未設定)ときはパスへ戻す(10)
2 不変条件: TASK-401(リネームは切替でない)・TASK-393/391(倍率は DOM に出ていた文書へ保存)を ID で保つ。永続の ZoomStore.migrateZoom は残す(AC#2 の対象外)
3 消費経路: JS 4 か所(倍率通知・land・CSV 手動列幅・行への移動)、Swift の切替判定は ContentUpdatePlanner.isSwitch の 1 か所(rg で確認)、位置の取得、倍率の受信。DirectHTMLModeController.lastPath はパスのまま(12)
4 新しい状態: 倍率通知の ID に記録が無い(リネームの上書きで外れた)ときは捨てる。表示は無い(保存先の話)
5 順序: ID は filePath と同じ着地(finishLoading)で確定する。openFile 直後の未着地の描画は前の ID のまま = 前の文書として扱われる(今のパスと同じ)
6 高頻度: 描画の判定は Int 比較。record(withID:) の線形走査は倍率通知のときだけ
7 測るもの: リネームは監視のモック(simulateRename)から起こし、store の着地まで通す
8 世代: ID は内容と一緒に運ぶので、遅れた通知は出所の文書の ID を持つ
9 粒度: ID は窓内(WebView も窓ごと)。openFile / updateContent の documentID は既定値なしの必須引数
10 行数(実測): ViewerWindowController 975(上限 975。増やさない。呼び出しの引数を変えるだけ)、ViewerStore 391(閾値 400。+4 前後)、ViewerRenderer 385(handleRename の撤去で減る)、WindowDocuments 68。プロトコル準拠・注入クロージャは増えない。stored property は ViewerStore.pendingDocumentID と ViewerContentState.documentID(どちらも読み込み対象の既存の関心)
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 実装:
- 文書 ID = DocumentRecord.documentID(WindowDocuments が窓内で採番。外した記録の番号は使い回さない)。ViewerDocumentPresenter.openDocument が記録を作って store.openFile(_:documentID:) へ渡す(開く口は 1 本)。ViewerStore は setPendingURL(_:documentID:) で URL と ID を同時に差し替え、監視のリネームでは今の ID を保つ。着地(apply)で contentState.documentID へ確定する(世代が一致していれば開始後に openFile もリネームも無いので、pendingDocumentID をそのまま読める = 引数で運ばない)
- 描画: RenderDocument(url, documentID) を ViewerRenderer.updateContent へ渡す(既定値なし)。RenderedStateMirror.documentID、isFileOrModeSwitch は両方の ID があれば ID、無ければパスで比べる(判定点は ContentUpdatePlanner.isSwitch の 1 か所)
- JS: doc-path.ts → doc-id.ts(rename を削除)。倍率通知は {zoom, document}。land()・CSV 手動列幅・行への移動も ID で照合。viewer-bundle.js を作り直した
- 受信: ViewerRendererDelegate.didChangeZoom(_:forDocument:) の既定実装を外した(名前の変更で古い実装が黙って既定の何もしない実装に置き換わる形を作らない)。窓は documents.record(withID:)?.url へ保存、記録が無ければ捨てる
- 撤去(AC#2): ViewerRenderer.handleRename / ViewerBridge.renameDocPathScript / _mmdRenameDocPath / DocumentSurfaceSyncing.noteRename(Web・PDF の実装と DocumentCommandController の転送)。契約テストで _mmdRenameDocPath がバンドルに無いことを固定
- 位置: DocumentCommandController.saveCurrentScrollPosition(for: DocumentRecord) にし、応答時の record.url で通知(往復中のリネームで古いパスへ書かない)
- 挙動の差(改善): リネーム後の描画が JS で「切替」として着地しなくなった(先頭の目印へ戻らない)。CSV の手動列幅もリネームで消えなくなった
- 修正を戻すと落ちることを実測: (1) isFileOrModeSwitch をパス比較に戻す → switchIsJudgedByDocumentID の 2 ケース (2) リネームで pendingDocumentID を nil にする → DocumentRecordRenameTests.landedDocumentIDFollowsRecord(:87 documentID == original) (3) 位置の URL を往復前に捕まえる → DocumentCommandControllerTests.scrollPositionReplyFollowsRenameDuringRoundTrip(:161)
- responsibility-reviewer: 混在なし。Medium(pendingDocumentID の書き手が型で縛れていない)→ setPendingURL(_:documentID:) で同時に書き private(set) に。Low(記録を作って開く手順の重複)→ ViewerDocumentPresenter.openDocument に寄せた
- 検証(実測): swift test --skip PDF 2078 件 passed(known issue 1)、--filter PDF 103 件、jest 823 件、oxlint / format:check OK、xcodebuild 成功、swiftlint ベースライン差分なし(新規 0。既存の openViewer の行数だけ 53→52)、check-type-group-size OK(ViewerStore 400 / ViewerWindowController 974)
- 文書: native-app-design.md の WindowDocuments 行、viewer-rendering-dataflow.md の表示オプション節・JS 評価の口、cli-launch.md の行の表示、viewer-src/README.md を更新
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
WebView からの倍率の通知と描画の「同じ文書か」の判定を、パスではなく窓内の文書 ID(DocumentRecord.documentID)で行う形にした。ID はリネームで変わらないので、リネーム時に描画済みミラーと JS の文書パスを付け替える仕組み(handleRename / renameDocPathScript / _mmdRenameDocPath / noteRename)を撤去した。位置の取得も記録を捕まえて応答時のパスで保存する。TASK-393 / 401 の回帰テストを ID 版に移し、修正を戻すと落ちることを確認した。
<!-- SECTION:FINAL_SUMMARY:END -->
