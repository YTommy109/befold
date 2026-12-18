---
id: TASK-947.5
title: .git/index の監視をアプリで 1 つのハブにし、窓は購読する
status: Done
assignee: []
created_date: '2026-12-13T12:30:57Z'
updated_date: '2026-12-14T02:33:28Z'
labels:
  - refactor
dependencies: []
parent_task_id: TASK-947
priority: medium
type: task
ordinal: 898000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
各窓の SidebarGitStatusCoordinator が自前の GitIndexWatch(FileWatcher)を持ち、同じリポジトリを N 窓で開くと .git/index の監視が N 本になる。窓ごとの通知は別々の Task で届くため、GitDiffLoader の「1 回の変更を全窓へ 1 ターンで配る」前提(TASK-321 / 346)も構造上は保証されていない。libgit2 の git_repository はスレッド間で共有できないので(GitLibrary の doc、TASK-462)、ハンドルの共有はしない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 同じ indexURL を複数の窓が購読しても、監視(ウォッチャの生成)は 1 つで、最後の購読が解除されたら止まる(テストがある)
- [x] #2 監視の鍵は GitRepository.indexURL の結果(worktree ごとの index)で、linked worktree 同士の通知が混ざらない
- [x] #3 ハブは 1 回の変更を購読者全員へ await を挟まず同じターンで配る(破ると落ちるテストか構造がある)
- [x] #4 窓を閉じると購読が必ず解除され、閉じた後に古い結果で監視が張り直されない(TASK-300 の回帰テストが通る)
- [x] #5 libgit2 のリポジトリは今どおり操作ごとに開き、AC#4 の「ハンドルは 1 つ」をこの意味に読み替えたことを親の Notes に残す
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針(2026-12-13):
1. GitIndexWatchHub(befold/App/。@MainActor final class)を新設。index の URL(normalizedPathKey)ごとにウォッチャ 1 つと購読者の一覧を持つ。subscribe(indexURL:onChange:) は購読(Subscription)を返し、最初の購読でウォッチャを作り、最後の購読の cancel で止める。変更の通知は購読者のクロージャを同期のループで順に呼ぶ(await を挟まない = 1 回の変更を同じターンで全窓へ配る)
2. GitIndexWatch は窓ごとのまま残し、自前のウォッチャの代わりにハブの購読を 1 つ持つ(update(indexURL:) で対象が変わったときだけ購読を張り替え、stop() で解除)。SidebarGitStatusCoordinator の使い方は変えない
3. ハブはアプリで 1 個。ViewerWindowManagerFactory が作り、ViewerWindowDependencies(既定値なしの束)に載せて窓へ配る。SidebarNavigator の makeGitIndexWatcher 引数(既定 FileWatcher)を gitIndexHub: GitIndexWatchHub(既定値なし)に置き換える。テストのナビゲータ生成(約 25 か所)は GitIndexWatchHub() を渡す
4. 鍵は GitStatusResult.indexURL(= GitRepository.indexURL。linked worktree では worktree ごとの index)の normalizedPathKey
5. AC#4: 窓を閉じる経路(SidebarGitStatusCoordinator.cancelPending → GitIndexWatch.stop)で購読を解除。閉じた後の古い結果は sequence で弾かれ update まで届かない(TASK-300 の回帰テストはそのまま通す)
6. libgit2 のリポジトリは操作ごとに開くまま。親 AC#4 の『ハンドル 1 つ』を『監視 1 つ・リポジトリは操作ごとに開く』と読み替えたことを親の Notes に残す

/review-design:
1 判定の真実の源: 購読の有無で監視を止める判定は購読者の数(事実)で、データの中身では決めない
2 不変条件: 『受け付けた結果でだけ監視を張り直す』(apply の accepted の後)は変えない。ハブは張る・止めるだけ
3 消費経路: ウォッチャの生成は GitIndexWatch.update の 1 か所だけ(rg で確認)。ハブへ移すのもこの 1 か所
4 新しい状態の表示: 無い
5 順序: 通知は同期のループ。ループ中に購読者が cancel(窓を閉じる)しても落ちないよう、配る前に一覧を写す。購読の cancel を 2 回呼んでも二重に数えない
6 高頻度経路: 通知 1 回につき購読者数の呼び出し。各窓は従来どおり .onlyIfIndexChanged で問い合わせる(git を起こすかの判定は窓側のまま)
7 測るもの: テストは生成と停止を数える偽のウォッチャで、ハブのウォッチャ数と停止を直接測る。同じターンで配ることは、偽ウォッチャの onChange を呼んだ直後(await なし)に全購読者の回数を読むテストで固定
8 世代管理: 変わらない(sequence による反映判定は窓側)
9 粒度: ハブはアプリで 1 個。ViewerWindowDependencies は既定値なしの束で、SidebarNavigator の引数にも既定値を付けない(渡し忘れはコンパイルエラー)。2 窓が同じハブを使うことは窓の生成経路のテストで確かめる
10 行数: SidebarGitStatusCoordinator / SidebarNavigator は引数の差し替えだけ。新しい型 GitIndexWatchHub は約 80 行。ViewerWindowController は変えない(束経由)
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 実装:
- GitIndexWatchHub(App/GitIndexWatchHub.swift)を新設。index の URL(normalizedPathKey)ごとにウォッチャ 1 つと購読者の一覧を持つ。最初の購読でウォッチャを作り、最後の購読が外れたら止める。通知は購読者全員へ同期のループで配る(await なし)
- GitIndexWatch(窓ごと)は自前のウォッチャの代わりにハブの購読を 1 つ持つ(張り替えは対象パスが変わったときだけ、の判定はそのまま)。SidebarGitStatusCoordinator の使い方は変えていない
- ハブは ViewerWindowManagerFactory が 1 個作り、ViewerWindowDependencies(既定値なしの束)で窓へ配る。SidebarNavigator / SidebarGitStatusCoordinator の makeGitIndexWatcher(既定 FileWatcher)を gitIndexHub: GitIndexWatchHub(既定値なし)に置き換えた。本体で作るのが factory だけであることは GitIndexWatchHubTests.hubIsCreatedOnlyByTheFactory(ソース走査)で固定
- 修正を戻すと落ちることを実測: (a) 購読ごとにウォッチャを作る → oneWatcherPerIndexUntilLastSubscriptionEnds / twoSidebarsShareOneWatch / deliversToAllSubscribersInTheSameTurn (b) Task で配る → deliversToAllSubscribersInTheSameTurn ほか 4 件 (c) GitIndexWatch.stop で解除しない → twoSidebarsShareOneWatch (d) 手放された購読を外さない → droppedSubscriptionStopsWatcherOnNextChange
- AC#4: 窓を閉じる経路(cancelPendingListing → SidebarGitStatusCoordinator.cancelPending → GitIndexWatch.stop)で購読を解除。閉じた後の古い結果は sequence で弾かれ update へ届かない(TASK-300 の回帰テスト SidebarNavigatorGitStatusTests ほかは変更なしで通る)
- responsibility-reviewer: High 0。M1(解除が明示の cancel にしか頼らない)→ ハブは購読を弱参照で持ち、手放された購読は次の通知・解除で外して最後ならウォッチャを止める形にした。M2(ViewerWindowDependencies の doc の前提)→ 『表示設定・ストアは AppStores、実行時の共有サービスは factory が 1 個作る』に更新。L1(注入クロージャ数の記述)→ SidebarNavigator の doc と type-group-exceptions を 3 → 2 に。L2(GitIndexWatch とハブの 2 層を畳む案)は見送り: 窓ごとの『いまどの index を見ているか』とアプリ単位の参照数は別の関心で、規定違反ではないとの評価
- 検証(実測): swift test --skip PDF 2091 件 passed(known issue 1)、--filter PDF 103 件、CLI 83 件、xcodebuild 成功、swiftlint ベースライン差分なし(新規 0)、check-type-group-size OK
- 文書: native-app-design.md の git 系の表に GitIndexWatchHub / GitIndexWatch の行を追加
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
'.git/index' の監視をアプリで 1 つのハブ(GitIndexWatchHub)にまとめ、窓のサイドバーは購読するだけにした。同じ index は何窓でもウォッチャ 1 つで、最後の購読が外れたら止まり、変更は全窓へ同じターンで同期に配る。鍵は GitRepository.indexURL なので linked worktree は別に見る。libgit2 のリポジトリは今どおり操作ごとに開く。
<!-- SECTION:FINAL_SUMMARY:END -->
