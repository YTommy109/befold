---
id: TASK-947.1
title: 窓の台帳をパスの辞書から窓の配列にし、ファイル切替とリネームでの鍵の付け替えをなくす
status: Done
assignee: []
created_date: '2026-12-13T12:30:48Z'
updated_date: '2026-12-14T02:33:25Z'
labels:
  - refactor
dependencies: []
parent_task_id: TASK-947
priority: medium
type: task
ordinal: 894000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ViewerWindowManager.controllers が [正規化パス: [窓]] の辞書で、文書の無い窓は DocumentlessWindows の別台帳にある。ファイル切替・リネームのたびに ViewerWindowSessionSync.remapController が detach/register で鍵を付け替え、文書が入るたびに台帳間の載せ替えも起きる。窓は高々数十なので、窓の現在の URL を走査して引けば鍵は要らない。テストの controllers[key] 約 100 箇所はヘルパーで置き換える。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 窓の台帳は窓の配列 1 本で、文書の有無で別の台帳に分かれない
- [x] #2 register/detach と remapController がパスの鍵を受け取らず、ファイル切替・リネームで台帳を書き換えない
- [x] #3 同じファイルを開いたときの既存窓の再利用・セッションの noteClosed 判定・復元時のキー窓決定が、窓の現在の URL の走査で従来どおり動く(既存テストが通る)
- [x] #4 台帳の型が辞書に戻ると落ちるテスト、または辞書を作れない構造がある
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
前提(コード参照): performFileSwitch は store.openFile の後に delegate.didSwitchFile を呼び、handleRename も store の pendingURL 更新後に onFileRenamed → delegate を呼ぶ。ViewerWindowController.fileURL は currentDocument.url(= store.currentURL)。よって delegate 時点で窓の fileURL は新しい URL になっている。
1. ViewerWindowManager.controllers を [ViewerWindowController] 1 本にする(文書の無い窓も含む)。allControllers は消して controllers を使う
2. func controllers(showing url: URL) -> [ViewerWindowController] を足し、fileURL?.normalizedPathKey の一致で走査する。hasReusableWindow / openViewer の再利用候補 / window(forPath:) / noteClosedIfNoWindowRemains がこれを使う
3. register(_:) / detach(_:) はキーを受け取らない。DocumentlessWindows は自前の配列を持たず、present で manager の register を呼ぶ(remove / forget は detach に統合)
4. ViewerWindowSessionSync.remapController を「永続ストアの追随」だけにする(detach/register を外す)。名前も recordDocumentChange 等に改める
5. テストの controllers[key] はヘルパー controllers(showing:) へ、documentless.controllers はテスト側の拡張(fileURL == nil の絞り込み)へ置き換える。型が配列であることをコンパイル時に固定するテストを置く
挙動の差: .currentTab の再利用で同じファイルの窓が複数あるとき、選ばれるのは「そのファイルを最初に表示した窓」から「最初に作られた窓」になる。

/review-design(2026-12-13)の結論: 方針変更なし。
1 真実の源: 窓がどのファイルを出しているかを、登録時の鍵でなく窓の今の fileURL から判定する。情報源が 1 つになり、鍵のずれが構造的に起きない
2 不変条件: 「窓はどちらか一方の台帳にだけ載る」(TASK-944.2)は、台帳が 1 本になれば自明に成り立つ
3 兄弟: パスで窓を引くのは hasReusableWindow / openViewer / window(forPath:) / noteClosedIfNoWindowRemains の 4 か所で、すべて controllers(showing:) に寄せる。フォルダー窓の照合(openFolder の folderURL 走査)はもともと走査なので変えない
4 表示: 該当なし(利用者に見える状態は増えない)
5 順序: 新しい窓の register 時点で fileURL は initialURL から引ける。rename・切替は delegate の前に store の URL が新しくなる(performFileSwitch / store.handleRename)。閉じるときは detach の後に残りを数える
6 コスト: 走査は開く・閉じる・切替・リネームのたびに窓の数 × normalizedPathKey(resolvingSymlinksInPath の lstat)。どれも利用者の操作 1 回につき 1 回で、高頻度の経路ではない。窓は高々数十
7・8: 該当なし(測定も非同期の差し替えも無い)
9 担保: テストで let _: [ViewerWindowController] = manager.controllers を置き、辞書へ戻すとコンパイルが落ちるようにする
10 行数: ViewerWindowManager グループは 394 行(上限 400)。鍵の処理と allControllers が消えて減る見込み。stored property と注入クロージャは増えない(DocumentlessWindows は配列を 1 つ失い、register のクロージャを 1 つ得る)
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 実装:
- 窓の一覧を ViewerWindowManager.controllers: [ViewerWindowController] の 1 本にし、DocumentlessWindows は自前の配列を持たず manager の register を呼ぶ(forget / remove は detach に統合)。パスで窓を引く 4 か所(hasReusableWindow / openViewer / window(forPath:) / noteClosedIfNoWindowRemains)は controllers(showing:) の走査に寄せた
- ViewerWindowSessionSync.remapController は recordDocumentChange に改名し、永続ストア(SessionStore / RecentDocumentsStore / BookmarkStore)の追随と noteOpened / noteClosed だけにした。台帳を書き換えるのは openViewer / DocumentlessWindows.present の register と viewerWindowWillClose の detach だけ
- 単純化の検討: allControllers(辞書の値 + 文書の無い窓)は controllers と同じになったので消した
- テスト: controllers[key] 約 100 か所を controllers(showing:) へ、documentless.controllers を documentlessControllers(テスト側の拡張 ViewerWindowManager+TestLedger.swift)へ置き換え。旧 controllers.count は鍵の数だったので documentPaths(パスの集合)で意味を保った。「同じファイルを二度開いても 1 つ」の 2 件は窓の数(controllers.count)で測るよう強めた。DocumentlessWindowRegistrationTests はマネージャを通さずに作った窓が切替で登録される前提だったので、documentless.open から開く本番の形に書き直した
- 担保: ViewerWindowLedgerTests が let _: [ViewerWindowController] = manager.controllers で型を固定する(辞書へ戻すとコンパイルが落ちる)。修正前のコードではこのテストはコンパイルできないため、戻して落ちることは実行では測っていない(コンパイル時の担保)
- 検証(実測): swift test --skip PDF 2075 件 passed(known issue 1)。xcodebuild build 成功。swiftlint は origin/main とのベースライン差分なし(既存の function_body_length が openViewer で 53→52 行)。check-type-group-size --check 通過、ViewerWindowManager グループ 394→382 行
- 責務: 型・プロトコル準拠・stored property は増えていない(DocumentlessWindows は配列を失い、注入クロージャが 2→3 で上限内)ので responsibility-reviewer は回していない
- native-app-design.md の ViewerWindowManager / ViewerWindowSessionSync / DocumentlessWindows の行とモジュールツリーを更新(yomiyasu で推敲、台帳→一覧)

挙動の差(既知・許容): Finder/CLI からの再オープン(.currentTab)で同じファイルを出す窓が複数あるとき、前面に出す窓が「そのファイルを最初に表示した窓」から「先に作られた窓」に変わる(一覧が開いた順に並ぶため)。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
窓の一覧をパスを鍵にした辞書と文書の無い窓の別台帳から、窓の配列 1 本にした。どのファイルの窓かは窓の今の fileURL を走査して引くので、ファイル切替・リネームで鍵を付け替える処理(remapController の detach/register)と、文書が入るたびの台帳の載せ替えが無くなった。切替・リネームで残る処理は永続ストアの追随だけ。型は ViewerWindowLedgerTests がコンパイル時に固定する。
<!-- SECTION:FINAL_SUMMARY:END -->
