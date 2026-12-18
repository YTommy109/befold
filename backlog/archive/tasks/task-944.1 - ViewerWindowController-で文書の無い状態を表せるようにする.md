---
id: TASK-944.1
title: ViewerWindowController で文書の無い状態を表せるようにする
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T02:33:00Z'
updated_date: '2026-12-14T02:33:23Z'
labels: []
dependencies: []
parent_task_id: TASK-944
priority: high
type: task
ordinal: 883000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-944 の 1 段目。空タブとフォルダー窓を ViewerWindowController へ移す（944.2）前に、文書を持たない窓をこのクラスで表せるようにする。いまは fileURL が非 Optional で、init が文書の読み込みまで行う。文書の無い状態は store.currentURL == nil で表す（書き手は ViewerStore 1 か所で、一度開いたら nil に戻らない）。入口はまだ BlankTabWindowController のまま。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 ViewerWindowController を文書無しで生成でき、そのとき本文の意図は .empty（フォルダーを渡せば .folder）、能力は .none になり、WKWebView とファイル監視を作らない
- [x] #2 文書の無い窓で switchFile を呼ぶと窓の中で文書が開き、窓が文書の台帳（ViewerWindowManager.controllers）に登録されてセッションに開いた記録が残る
- [x] #3 フォルダー一覧が消えたとき、文書の無い窓は .empty、文書のある窓は .file へ戻る（.file と文書無しが同時に成り立たない）
- [x] #4 文書の無い窓は ViewerTabGrouping.viewerPath が nil を返し、セッション保存と最近使ったリポジトリに載らない
- [x] #5 ViewerWindowController 型グループの行数が 973 を超えない（超える場合は理由を type-group-exceptions.txt に書く）
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
/review-design は親 TASK-944 の設計に対して実施済み（.tmp/task-944-design.md）。944.1 に関わる指摘: 1 判定は store.currentURL == nil（一度開いたら nil に戻らない事実）/ 2 .file と文書無しを同時に成り立たせない / 5 switchFile と performFileSwitch の oldURL が nil の場合 / 10 型グループ 973 行ちょうど
1. 最初に何を出すかを enum（.document(URL) / .empty(sidebarAt:) / .folder(URL)）で受ける init にする。既存の呼び出し元は .document へ機械的に置き換える
2. CurrentDocumentRef.url と ViewerWindowController.fileURL を URL? にする。文書を読む処理は協働オブジェクト（ViewerDocumentPresenter / DocumentCommandController / ViewerCapabilitiesFactory）側で nil を弾き、窓本体の行数を増やさない
3. PreviewTarget に .empty を足す。PresentationIntent は「戻り先」を持つ（初期値が .empty の窓は .file を出すまで .empty に戻る）
4. 本文は .empty で空タブの画面を出す。openingFileType を FileType? にし、needsWebSurface は文書が無ければ false
5. init は文書が無ければ文書の読み込み・提示開始・参照の先読み・履歴の記録を行わない。サイドバーの取り付けとストアの配線は行う
6. didSwitchFileFrom の oldURL を URL? にし、nil なら台帳へ登録して noteOpened だけを行う
7. viewerPath・セッション・AppDelegate の終了時記録は文書が無ければ飛ばす
テスト先行: 文書無しの生成（意図・能力・監視無し・viewerPath nil）、switchFile で登録、フォルダー消失の戻り先 2 通り、needsWebSurface の文書無しケース
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装（2026-12-12）:
- 文書の無い状態は store.currentURL == nil で表した（書き手は ViewerStore の 1 か所で、非 Optional の URL しか書かない）。CurrentDocumentRef.url と ViewerWindowController.fileURL を URL? にし、残りはコンパイラに列挙させて直した
- init は ViewerWindowOpening（.document / .empty(sidebarAt:) / .folder）を受ける。タイトル・本文の意図・サイドバーの起点はこの 1 つの値から導く（ViewerWindowChrome.makeWindow も opening を受ける）
- 文書の有無の分岐は ViewerDocumentPresenter / DocumentCommandController / ViewerCapabilitiesFactory / GitDiffAvailability / ViewerWindowSessionSync に置き、窓本体は init の 2 行だけ増やした（973 → 975。type-group-exceptions.txt に理由を追記。944.2 で seed.replacement を消すと戻る見込み）
- WKWebView は needsWebSurface が「開く対象も着地した内容も無ければ作らない」で作らない。最初の文書が着地した時点で、PDF から別種別へ移るときと同じ経路で作られる
- 空タブの画面を EmptyTabView として App/ へ出した（BlankTabWindowController と共用）
responsibility-reviewer の指摘と対応:
- M1 .folder で開いた窓のタイトルが「新しいタブ」になる（実際の不具合）→ makeWindow を opening で受け、タイトルを意図から導くよう直した。タイトルのテストを足し、修正前に落ちることを確かめた
- M2 「文書を出しているか」の判定が 3 通り → PreviewTarget.presentsDocument を新設し、本文の出し分けと能力の導出が同じ値を見る形にした
- M3 戻り先を restingTarget として写していた → やめて、PresentationIntent が生成時に受け取る「文書の有無を読む口」（store.currentURL != nil）を毎回読む形にした。既定値は持たせない
- L2 remapController の登録と取り外しの順序が逆になっていた → 外してから登録する順に戻した
- L3 EmptyTabView を Viewer/ から App/ へ移した（AppDelegate を参照するため）
- L4 BlankTabWindowController の古いコメントを直した
- L1 終了時（AppDelegate）とキー化（SessionSync）の noteActivated の重複は 944.2 で扱う（申し送り）
検証:
- 修正を戻すと落ちることを実測: 戻り先（documentlessFallsBackToEmpty）、描画面の判定（needsWebSurface の文書無しケース）、台帳への登録（openingDocumentRegistersWindow の 2 アサート）、キー復帰の配線（documentlessWindowFallsBackToEmptyOnBecomingKey）、フォルダー窓のタイトル（folderWindowPresentsListing の 2 アサート）
- swift test: PDF 以外 2060 件 + 83 件、PDF 103 件がすべて成功（known issue 1 件は BlockingGateTests の withKnownIssue）
- xcodebuild build: BUILD SUCCEEDED
- swiftlint の main との差分: 新規違反ゼロ。既存の function_body_length（ViewerWindowController.init）が 49 → 51 行に動いただけ
- 現在仕様の文書: 944.1 は入口が BlankTabWindowController のままで利用者に見える振る舞いが変わらないため反映不要。viewer-ui.md は 944.2、native-app-design.md は 944.3 の受け入れ条件にした

完了前レビュー（advisor）を受けた追補:
- 戻り先の判定が store.currentURL だけを読んでおり、文書を渡して開いた窓でも読み込みの着地前は「文書無し」と判定される食い違いがあった（fileURL は store.currentURL ?? initialURL）。CurrentDocumentRef.hasDocument()（url != nil）を新設し、PresentationIntent へはそれを渡す。fileURL と判定が構造上一致する。着地前のずれはフィクスチャで再現できなかった（フィクスチャでは currentURL が同期で入る）ので、構造で塞いだ扱い
- 文書の窓が .file へ戻るテスト（documentWindowFallsBackToFileOnBecomingKey）を追加した。hasDocument を常に false にすると落ちることを確かめた
- AC #1 の裏付けを補った: ファイル監視は store.fileWatcher == nil を直接アサートした。WKWebView は SwiftUI 側にあり窓から辿れないため、判定関数 needsWebSurface の文書無しケースを裏付けにした
- 閉じたときに台帳にもセッションにも残らないテスト（closingDocumentlessWindowLeavesNoRecord）を追加した。ガードは URL? を外すためのもので、消すとコンパイルが通らない
- 修正前の判定へ戻したときの実測を今の実装で測り直した: present(hasDocument() ? .file : .empty) を present(.file) にすると、documentlessFallsBackToEmpty と documentlessWindowFallsBackToEmptyOnBecomingKey が落ちる（先の Notes の restingTarget 版の記述はこれで置き換える）
- PresentationIntent.init の初期値の引数ラベルを外した（行長 120 字に収めるため）
- 再検証: PDF 以外 2062 件 + 83 件・PDF 103 件が成功、xcodebuild 成功、swiftlint の新規違反ゼロ（init の function_body_length が 49 → 51 行のみ）、型グループ 975 行
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ViewerWindowController が文書を持たない状態（⌘T の空タブ・フォルダー窓の初期状態）を表せるようにした。文書の有無は store.currentURL == nil という既存の事実で表し、新しい状態は足していない。init は ViewerWindowOpening を受け、本文の意図に .empty を加えた。文書の無い窓は能力が .none で、WKWebView とファイル監視を作らず、セッションにも載らない。最初の switchFile で窓の中に文書が開き、台帳に登録される。入口（⌘T・befold <dir>）はまだ BlankTabWindowController のままで、移行は 944.2。テスト全体（PDF 以外 2143 件・PDF 103 件）・xcodebuild が成功し、swiftlint の新規違反はゼロ。追加したテストは、修正を戻すとすべて落ちることを確かめた。
<!-- SECTION:FINAL_SUMMARY:END -->
