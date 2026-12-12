---
id: TASK-944.2
title: 空タブとフォルダー窓の入口を ViewerWindowController へ移し、置き換えの機構を消す
status: To Do
assignee:
  - '@claude'
created_date: '2026-12-12T02:33:03Z'
updated_date: '2026-12-12T03:04:02Z'
labels: []
dependencies:
  - TASK-944.1
parent_task_id: TASK-944
priority: high
ordinal: 884000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-944 の 2 段目。944.1 で文書の無い ViewerWindowController が作れるようになったら、⌘T と befold <dir> の入口をそこへ移す。空タブでファイルを選ぶと窓を置き換える仕組み（close(replacedBy:)・ViewerDocumentWindow.replacement・blankTabToReplace・lastBlankTabOpen・Seed.replacement）は、窓の中の切替に変わるので不要になる。#814 は、窓の型が 1 つになり ActiveViewerProvider.fromMainWindow が文書の無い窓も返すことで直る。決定: 起点の無い ⌘T はホームを起点に畳んだサイドバーで始める。フォルダー窓の再利用候補は、本文の意図が同じフォルダーの全ての窓。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 BlankTabWindowController（+Sidebar）・BlankTabSidebarContext・close(replacedBy:)・ViewerDocumentWindow.replacement・blankTabFromMainWindow が無くなり、is/as? BlankTabWindowController の判定が無い
- [ ] #2 #814: 文書の無い窓で View メニューのサイドバー 3 項目が有効になる（修正前に落ちるテストで確かめる）
- [ ] #3 空タブでファイルを選ぶと、同じタブで文書が開く。存在しないファイルなら空タブの画面のまま
- [ ] #4 空タブを起点に複数のファイルを続けて開くと、どのファイルも失われない（解決時に起点がもう文書を持っていれば新しいタブにする）
- [ ] #5 起点の無い ⌘T の窓は、ホームを起点に畳んだサイドバーで始まる
- [ ] #6 befold <dir> は、本文の意図が同じフォルダーの一覧である窓（文書のある窓を含む）を再利用し、再利用した窓にも CLI の表示オプションを当てる
- [ ] #7 文書の無い窓のリスト（BlankTabCoordinator.controllers の後継）を持ち、文書が入った窓はそこから外れる
- [ ] #8 docs/dev/viewer-ui.md の「空タブとタブの移動」と「フォルダーの窓」の節が、置き換えではなく窓の中の切替になった振る舞いに更新されている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
944.1 からの申し送り: (1) AppDelegate.applicationShouldTerminate と ViewerWindowSessionSync.viewerWindowDidBecomeKey が同じ noteActivated（文書が無ければ飛ばす）を重複して持つ。SessionSync に 1 つの口を作り AppDelegate もそこを通す（responsibility-reviewer L1） (2) サイドバーの起点は現在 seed.replacement?.position が ViewerWindowOpening.sidebarDirectory より優先される。置き換えの機構を消すときに position ごと消し、起点を opening の 1 つにする (3) ViewerWindowController 型グループは 975 行（例外上限）。seed.replacement の 2 行を消したら上限を実測値へ戻す
<!-- SECTION:NOTES:END -->
