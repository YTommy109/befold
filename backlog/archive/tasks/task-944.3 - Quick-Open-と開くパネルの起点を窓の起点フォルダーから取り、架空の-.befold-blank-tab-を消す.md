---
id: TASK-944.3
title: Quick Open と開くパネルの起点を窓の起点フォルダーから取り、架空の .befold-blank-tab を消す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T02:33:06Z'
updated_date: '2026-12-14T02:33:24Z'
labels: []
dependencies:
  - TASK-944.2
parent_task_id: TASK-944
priority: medium
type: task
ordinal: 885000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-944 の 3 段目。文書の無い窓の Quick Open は、サイドバーのフォルダー直下に置いた架空のファイル（.befold-blank-tab）を起点にしている。Quick Open の環境がファイルの URL しか受け取らないため。944.2 の後は窓が 1 種類なので、起点フォルダー（文書の親、無ければサイドバーのフォルダー）を窓が返せば、架空のファイルは要らない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Quick Open と開くパネルの初期フォルダーが、窓の起点フォルダー 1 つから決まる
- [x] #2 .befold-blank-tab が無くなり、文書の無い窓の Quick Open がサイドバーのフォルダーを起点に候補を出す
- [x] #3 docs/dev/native-app-design.md の窓の構成が更新されている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
## 方針（調査 2026-12-12）
起点のフォルダーを独自に組む箇所は 2 つ: QuickOpenCoordinator（文書が無ければサイドバーのフォルダ直下の架空のファイル .befold-blank-tab）と DocumentOpener.presentOpenPanel（文書の親 ?? サイドバーのフォルダ）。git 索引の API はファイル URL を受け、ディレクトリ版 repositoryRoot(forDirectoryAt:) が既にダミーの子要素を内側に閉じている。架空のファイルはそれのアプリ側の再実装。

1. ViewerWindowController に originDirectory（文書の親、無ければサイドバーの表示中フォルダ）を 1 つ置き、2 箇所はこれを読む
2. AppQuickOpenEnvironment は currentFileURL の代わりに originDirectory を受ける。QuickOpenCandidates.collect は anchorFile の代わりに anchorDirectory を受け、GitFileIndexing の拡張に trackedFileIndex(forDirectoryAt:) / warm(forDirectoryAt:) を足す（forDirectoryAt: の既存パターン）。collect の doc にあった『ディレクトリを渡すと取りこぼす』罠も消える
3. OpenPanelDirectoryResolver（a ?? home だけ）とそのテストを消し、DocumentOpener は controller?.originDirectory ?? home
4. テスト: 窓の originDirectory（文書あり＝親 / 文書無し＝サイドバーのフォルダ）、Quick Open 環境がディレクトリ起点で追跡索引の候補を出す

## 設計レビュー（/review-design のチェックリスト）
1 判定の源: fileURL とサイドバーの表示中フォルダという事実から導く。データの空きで判定しない
2 不変条件: 窓が無いときの Quick Open（ホーム・履歴とブックマークのみ）は originDirectory=nil で維持
3 消費経路: rg で『deletingLastPathComponent() ?? / currentDirectory』を数え 2 箇所のみ。両方を同じプロパティへ
4 表示: 新しい状態なし
5 寿命: computed。キャッシュしない
6 高頻度: パネルを開くときだけ
7 測るもの: 窓のプロパティを直接測り、環境はディレクトリ起点で索引が引けることを測る
8 非同期の世代: 該当なし（パネルを開いた時点の値を 1 回読むだけ）
9 粒度の担保: 2 消費者が同じプロパティを読む構造。架空のファイル名は rg で 0 件
10 型グループ: ViewerWindowController 973 → +4 程度。窓の状態から導く値で、受け皿は窓が妥当（例外値を実測へ更新）
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 実装結果（2026-12-12）
- 起点のフォルダーは ViewerWindowOpenPolicy.originDirectory(of:)（文書の親 ?? サイドバーの表示中フォルダー、窓が無ければ nil）の 1 つ。計画では窓のプロパティにする予定だったが、ViewerWindowController の型グループが 973 → 978 になり恒久例外の上限を超えるため、開き方の判定を集める ViewerWindowOpenPolicy の純粋関数にした（窓の行数は 973 のまま）。
- Quick Open: AppQuickOpenEnvironment は currentFileURL の代わりに originDirectory を受け、QuickOpenCandidates.collect は anchorFile の代わりに anchorDirectory を受ける。GitFileIndexing の拡張に trackedFileIndex(forDirectoryAt:) / warm(forDirectoryAt:) を足した（既存の repositoryRoot(forDirectoryAt:) と同じ契約合わせ）。.befold-blank-tab は消え、collect の doc にあった『ディレクトリを渡すと取りこぼす』罠も無くなった。
- 開くパネル: OpenPanelDirectoryResolver（a ?? home のみ）とそのテスト 2 件を削除し、originDirectory(of:) ?? home にした。
## 検証
- テスト: PDF 以外 2060 + 83、PDF 103 すべて成功（known issue 1）。xcodebuild 成功。swiftlint は main と差分なし。
- 戻すと落ちる: 起点をサイドバーのフォルダーだけにすると originDirectoryFollowsDocumentOrSidebar が失敗（サイドバーを文書の外へ動かした状態で測る）。索引をフォルダーそのものをファイルとして引くと quickOpenCollectsFromTrackedIndexAtRepositoryRoot と queriesInsideAnchorDirectory が失敗。
- 文書: native-app-design.md の QuickOpenCoordinator の行、viewer-ui.md の空タブの節の起点の文を更新（yomiyasu の検査で候補 0）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Quick Open と ⌘O のパネルの起点を ViewerWindowOpenPolicy.originDirectory(of:) の 1 つにまとめ、文書の無い窓の Quick Open が使っていた架空のファイル .befold-blank-tab を消した。git 索引はフォルダー起点の forDirectoryAt: 版で引く。OpenPanelDirectoryResolver を削除。全テスト・xcodebuild・swiftlint 差分なし。
<!-- SECTION:FINAL_SUMMARY:END -->
