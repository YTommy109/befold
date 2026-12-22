---
id: TASK-944.2
title: 空タブとフォルダー窓の入口を ViewerWindowController へ移し、置き換えの機構を消す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T02:33:03Z'
updated_date: '2026-12-14T02:33:24Z'
labels: []
dependencies:
  - TASK-944.1
parent_task_id: TASK-944
priority: high
type: task
ordinal: 884000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-944 の 2 段目。944.1 で文書の無い ViewerWindowController が作れるようになったら、⌘T と befold <dir> の入口をそこへ移す。空タブでファイルを選ぶと窓を置き換える仕組み（close(replacedBy:)・ViewerDocumentWindow.replacement・blankTabToReplace・lastBlankTabOpen・Seed.replacement）は、窓の中の切替に変わるので不要になる。#814 は、窓の型が 1 つになり ActiveViewerProvider.fromMainWindow が文書の無い窓も返すことで直る。決定: 起点の無い ⌘T はホームを起点に畳んだサイドバーで始める。フォルダー窓の再利用候補は、本文の意図が同じフォルダーの全ての窓。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 BlankTabWindowController（+Sidebar）・BlankTabSidebarContext・close(replacedBy:)・ViewerDocumentWindow.replacement・blankTabFromMainWindow が無くなり、is/as? BlankTabWindowController の判定が無い
- [x] #2 #814: 文書の無い窓で View メニューのサイドバー 3 項目が有効になる（修正前に落ちるテストで確かめる）
- [x] #3 空タブでファイルを選ぶと、同じタブで文書が開く。存在しないファイルなら空タブの画面のまま
- [x] #4 空タブを起点に複数のファイルを続けて開くと、どのファイルも失われない（解決時に起点がもう文書を持っていれば新しいタブにする）
- [x] #5 起点の無い ⌘T の窓は、ホームを起点に畳んだサイドバーで始まる
- [x] #6 befold <dir> は、本文の意図が同じフォルダーの一覧である窓（文書のある窓を含む）を再利用し、再利用した窓にも CLI の表示オプションを当てる
- [x] #7 文書の無い窓のリスト（BlankTabCoordinator.controllers の後継）を持ち、文書が入った窓はそこから外れる
- [x] #8 docs/dev/viewer-ui.md の「空タブとタブの移動」と「フォルダーの窓」の節が、置き換えではなく窓の中の切替になった振る舞いに更新されている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
設計: .tmp/task-944.2-design.md（/review-design 済み）。
1. ViewerWindowManager.makeController を opening: ViewerWindowOpening で受ける
2. BlankTabCoordinator を DocumentlessWindows に作り替える（文書の無い窓のリスト・⌘T・openFolder。生成はマネージャのクロージャ）。起点の無い ⌘T は畳んだサイドバーで始める。openFolder の候補は allControllers（文書の無い窓を含む）を本文の意図で絞る
3. openViewer: .currentTab + 起点が viewer の窓なら、文書が無ければ起点で switchFile、あれば .newTab/.afterSource/選択。blankTabToReplace・effectiveDisposition の空タブ変換・replacement・close(replacedBy:) を消す。tabBatchDisposition と DocumentOpener の直列化は「文書の無い viewer」で判定する
4. ActiveViewerProvider を fromMainWindow 1 本に。#814 は validateMenuItem からメニュー状態を作る関数を切り出してテストする（修正前に落ちることを確かめる）
5. ViewerDisplayOptionsApplier.apply(_:toFolderWindow:) / folderSeed を消し apply(_:to:forceSidebarVisible:) に寄せる
6. Quick Open の起点と ⌘O の初期フォルダーは fileURL ?? サイドバーのフォルダー（.befold-blank-tab は 944.3 まで残す）
7. BlankTabWindowController（+Sidebar）・BlankTabSidebarContext・SidebarInheritance の Replacement/position を消す
8. 申し送り: noteActivated を SessionSync の 1 つの口へ、サイドバーの起点を opening 1 つへ、型グループ上限を実測値へ
9. テストを書き換え、viewer-ui.md を更新する
決定（ユーザー確認）: 文書の無い窓から同じグループで既に開いているファイルを開いても、文書の窓と同じくその場で開く
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
944.1 からの申し送り: (1) AppDelegate.applicationShouldTerminate と ViewerWindowSessionSync.viewerWindowDidBecomeKey が同じ noteActivated（文書が無ければ飛ばす）を重複して持つ。SessionSync に 1 つの口を作り AppDelegate もそこを通す（responsibility-reviewer L1） (2) サイドバーの起点は現在 seed.replacement?.position が ViewerWindowOpening.sidebarDirectory より優先される。置き換えの機構を消すときに position ごと消し、起点を opening の 1 つにする (3) ViewerWindowController 型グループは 975 行（例外上限）。seed.replacement の 2 行を消したら上限を実測値へ戻す

## 実装結果（2026-12-12）
- 受け皿: ViewerWindowManager が 392/400 行だったため、BlankTabCoordinator を git mv して DocumentlessWindows（84 行）に書き換え、⌘T・フォルダーを開く口と文書の無い窓の台帳を持たせた。窓は ViewerWindowController で、文書が入ると register が台帳を移し、開かずに閉じれば ViewerWindowManager.forget が外す（台帳の書き手は manager だけ）。
- 置き換えの機構（Seed.replacement / ViewerDocumentWindow.replacement / blankTabToReplace / Origin の読み替えフラグ）を消し、文書の無い窓を起点にした .currentTab はその窓の中で switchFile する（ViewerWindowOpenPolicy.documentlessHost）。解決時に起点がもう文書を持っていれば effectiveDisposition が .newTab にし、起点の直後へ置く（AC #4）。
- 決定 d（同じグループで開いているファイルでも空タブの中で開く）に合わせ、既存タブを選んで空タブを閉じるテストは『その場で開く』へ書き換えた。
- 空タブのツールバーは文書の窓と同じ構成（サイドバー追跡の区切りを含む）になった。サイドバーの追随も文書タブの規則（TASK-708 のツリー展開）に揃った。
- SidebarNavigatorHost.presentedTarget を非オプショナルにした（nil を返していたのは消した BlankTabWindowController だけ）。
- 責務レビュー（responsibility-reviewer）: M1 台帳の書き手が 3 型に散る → forget を manager に足して解消。L2 判定の重複 → ViewerWindowOpenPolicy.documentlessWindow(of:) に集約し private viewer を ActiveViewerProvider.viewer(of:) に置換。L3 doc の付け違い → 修正。L1（openFolder の候補をクロージャでなく引数で受ける）は見送り: 呼び出し 10 箇所（テスト）を変える割に得るのは読み取り専用クロージャ 1 本の削減で、入口を manager へ移すと manager が 400 行上限に達するため。
## 検証
- テスト: PDF 以外 2060 + 83、PDF 103 すべて成功（意図した known issue 1）。xcodebuild 成功。swiftlint の main 比で真の新規 0（数値のみ: ViewerWindowController.init 51→50 行、openViewer 50→53 行）。
- 戻すと落ちる: #814 のテスト blankTabEnablesSidebarMenuItems は修正前に 2 件失敗。決定 a（畳む行を消す）で noSourceStartsCollapsedAtHome が失敗。決定 b（候補を文書の無い窓だけにする）で folderListingInDocumentWindowIsReused が 2 件失敗。
- 型グループ: ViewerWindowController 975→973（例外値を 973 へ下げた）、ViewerWindowManager 397、DocumentlessWindows 84。
- 文書: viewer-ui.md の空タブ・ディレクトリを開く・ドロップの節と、native-app-design.md の構成図・DocumentOpener / ViewerWindowManager / ViewerWindowOpenPolicy / DocumentlessWindows の行を更新（yomiyasu で推敲）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
文書を持たない窓（空タブ・フォルダー窓）を ViewerWindowController に一本化し、BlankTabWindowController と空タブの置き換えの機構を消した。文書の無い窓でファイルを選ぶと窓の中で開く。台帳は DocumentlessWindows。#814（空タブで View メニューのサイドバー項目が無効）を修正。起点の無い ⌘T はホームから畳んで始まり、befold <dir> は文書のある窓も含めて同じフォルダーの一覧を再利用する。全テスト・xcodebuild・swiftlint 新規 0。残り: TASK-944.3（Quick Open の起点 .befold-blank-tab と開くパネルの起点）。
<!-- SECTION:FINAL_SUMMARY:END -->
