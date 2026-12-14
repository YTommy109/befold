---
id: TASK-947.6
title: サイドバーの一覧・git 状態・展開を 1 つの値にし、契機ごとに 1 回の代入で反映する
status: Done
assignee: []
created_date: '2026-12-13T12:30:59Z'
updated_date: '2026-12-14T02:33:29Z'
labels:
  - refactor
dependencies: []
parent_task_id: TASK-947
priority: medium
type: task
ordinal: 899000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
FileListModel を 7 つの協力型が書き換え、世代番号が 4 系統(git の sequence、一覧の generation、展開の generations/epoch、基準ディレクトリの generation)ある。一覧と git 状態はすでに 1 ターンで反映される経路があるが、展開は子リストの着地ごとに setEntries が走り、レビュー表示の自動展開は最低 2 回に分かれる。ディレクトリを表す値(currentDirectory / entriesDirectory / rootDirectory / snapshotRoot)のうち currentDirectory と rootDirectory は移動の意図なので値に入れない。ADR 0003 は判定が FileListGitStatusGate へ移った現状とずれている。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 一覧・git 状態・展開済みの行が 1 つの Equatable な値で表され、FileListModel への書き込み口はその値の代入 1 本になる
- [x] #2 「1 回で反映」は契機(一覧の着地・git 状態の着地・子リストの着地)ごとに値まるごとを 1 回代入すること、と定義する。絞り込み OFF で一覧と git 状態を別々に出す経路(TASK-297)は残し、子リストを時間で待ってまとめることはしない
- [x] #3 git 状態の反映判定は FileListGitStatusGate を通る 1 か所のまま(ADR 0003)で、ADR 0003 の記述を現状に合わせる
- [x] #4 hasLoadedEntries の意味(TASK-530 / 650)、同じ値なら代入しない最適化(TASK-646)、選択の維持とスクロール要求の再試行が保たれる
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針: FileListModel に入れ子の値 Contents(entries=展開済みの行 / directory / didFailListing / hasLoadedEntries / gitStatus。Equatable)を置き、観測対象への書き込みを private func commit(_:) の 1 本にする。entries / entriesDirectory / didFailListing / hasLoadedEntries / gitStatus は Contents からの読み取り専用の computed にする。
- setEntries: 次の Contents を組み、同じディレクトリの保留中の git 状態(gate.promote)もその値に入れて commit 1 回。今は entriesDirectory・didFailListing・entries・hasLoadedEntries・gitStatus を別々に書いている
- applyGitStatus: 判定は FileListGitStatusGate のまま(AC#3)。.apply なら gitStatus を差し替えた値を commit
- commit は同値なら代入しない(TASK-646 / 532)。applyRows の列挙式の同値判定(hasLoaded・directory・didFail・entries の 4 つ)を撤去し、値まるごとの比較へ置き換える(CLAUDE.md の『列挙式の比較をミラー全体比較へ』)。entryIndex は entries が変わったときだけ作り直し、onGitStatusChange は gitStatus が変わったときに代入後の整った状態で 1 回呼ぶ。retryPendingScroll は変わったときだけ
- テスト専用だった entries の setter(テスト 25 か所)は撤去し、setEntries(_, for: model.entriesDirectory, didFailEnumeration: false) へ書き換える
- currentDirectory / rootDirectory は移動の意図なので値に入れない(Description のとおり)
- 子リストの着地は今どおり scheduleRebuild で同じ時期のぶんを 1 回の組み直しにまとめ、時間で待ってまとめることはしない。TASK-297 の分離経路(一覧と git 状態を別々に出す)は残る(AC#2)
- ADR 0003 に、判定が FileListGitStatusGate へ移り、観測対象への書き込みが Contents の代入 1 本になった現状を追記する

/review-design(10 項目):
1 判定の真実の源: 同値判定は値の全体比較で、中身の有無では判定しない。hasLoadedEntries は値の一部として運ぶ(TASK-530 / 650 の意味は変えない)
2 不変条件: 『一覧が届くまで git 状態を保留』は gate が持ったまま。promote を値の組み立てに入れるので、一覧と状態が同じ代入で揃う
3 兄弟判断: 同値判定は applyRows と setGitStatus の 2 か所にあった。どちらも commit 1 か所へ寄せる。rg で setEntries / applyGitStatus の呼び出し元は各 1 か所(SidebarTreePresenter / SidebarGitStatusCoordinator)
4 新しい表示状態: 増えない
5 順序: onGitStatusChange は今 entries の didSet の中(entriesDirectory は代入済み)で呼ばれる。新しい形では値の代入後に呼ぶので、読み手(revealChangedFolders)はより整った状態を見る。retryPendingScroll の順も変わらない(一覧の代入の後)
6 高頻度経路のコスト: 観測の単位が Contents になるので、git 状態だけの変化で entries を読む View(一覧の body)も再評価される。今も変更のみ表示では listFilter が gitStatus を読むので同じ。OFF のときだけ増えるが、git の着地はフォーカス復帰と index 変更の契機だけで、同値の着地は commit が弾く
7 測るものと守るもの: 『代入 1 本』はソース走査のテスト(contents への代入が commit の中の 1 か所)、同値で代入しないことは観測(withObservationTracking)で測る
8 世代管理: gate の sequence はそのまま。新しい世代番号は増やさない
9 粒度: Contents は窓ごと(FileListModel ごと)。書き込み口を private にするので外から破れない
10 型の行数: FileListModel 349 → 約 360、SidebarTreePresenter 396 → 約 385(同値判定の撤去)。プロトコル準拠・注入クロージャは増えない。stored property は entriesDirectory / didFailListing / hasLoadedEntries / gitStatus / entries の 5 つが contents 1 つになる
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 実装:
- FileListModel.Contents(一覧の側 Listing = 行(展開済みの子行を含む)・directory・didFailListing・hasLoadedEntries と、gitStatus)を Equatable な 1 つの値にした。観測対象への書き込みは private func commit(_:) の 1 本で、entries / entriesDirectory / didFailListing / hasLoadedEntries / gitStatus は読み取り専用の computed
- setEntries は保留中の git 状態の昇格(gate.promote)を同じ値に入れて commit 1 回。以前は entriesDirectory・didFailListing・entries・hasLoadedEntries・gitStatus を別々に書いていた。applyGitStatus は FileListGitStatusGate の判定のまま(AC#3)、.apply のときに commit
- commit は同値なら書かない(TASK-532 / 646)。SidebarTreePresenter.applyRows の列挙式の同値判定(4 つの比較)を撤去し、値まるごとの比較へ置き換えた。索引は行が変わったときだけ作り直し、onGitStatusChange は両方の代入の後に 1 回呼ぶ。retryPendingScroll は変わったときだけ
- テスト専用だった entries の setter を撤去し、テスト 25 か所を setEntries(_, for: model.entriesDirectory, didFailEnumeration: false) へ書き換えた
- 振る舞いの差: 行が同じで同じディレクトリの保留中の git 状態がある場合、以前は setEntries が呼ばれず昇格しなかった。今は同じ値に入れて反映する
- responsibility-reviewer: High 0。M1(観測の単位が contents 1 つになり、展開のたびに全行のバッジ・ヘッダーが、git の着地のたびに一覧の絞り込みが再評価される)→ 値と書き込み口は 1 つのまま、保存先を listing と storedGitStatus の 2 つに分けた。L1/L2(消えた setGitStatus・didSet を指す doc)→ SidebarTreePresenter / SidebarExpansion の doc を commit に合わせた。L3 → commit の doc に購読者から同期で呼び返さない注意を追記。L4(構造テストの検知範囲)→ self. 付きと append/remove/insert も数える正規表現にした
- 修正を戻すと落ちることを実測: (a) 索引を作り直さない → FileListModelLookup ほか 5 件 (b) 昇格を値に入れない → 移動先の git 状態が一覧より先に届く系 2 件 (c) 属性ごとの書き込みを足す → FileListModelContentsTests (d) onGitStatusChange を呼ばない → SidebarNavigatorReviewExpansion の 1 件 (e) 読み手が両方の保存先に依存する形(観測の単位をまとめた状態)→ listingAndGitStatusAreObservedSeparately の両方向。保存先への同値の再代入だけでは Observation が汚れないので空振りする(memory: observation-skips-equal-value-writes)
- AC#2: 子リストの着地は従来どおり scheduleRebuild で同じ時期のぶんを 1 回の組み直しにまとめる。時間で待ってまとめることはしていない。TASK-297 の分離経路は残る
- 検証(実測): swift test --skip PDF 2093 件 passed(known issue 1)、--filter PDF 103 件、CLI 83 件、xcodebuild 成功、swiftlint ベースライン差分なし(新規 0)、check-type-group-size OK(FileListModel 398 / SidebarTreePresenter 372)
- 文書: ADR 0003 に『現状(2026-12-13 時点)』の節を追加(判定が FileListGitStatusGate へ移り、採番は SidebarGitStatusCoordinator、書き込みは commit 1 本)。native-app-design.md の FileListModel の行を更新
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
サイドバーの一覧・git 状態・展開済みの行を FileListModel.Contents という 1 つの Equatable な値にし、観測対象への書き込みを commit 1 本にした。契機ごとに値まるごとを 1 回渡し、同じ値なら書かない。保留していた git 状態は一覧と同じ書き込みで入る。観測の単位は一覧と git 状態の 2 つに分けて再評価の広がりを防いだ。ADR 0003 に現状を追記。
<!-- SECTION:FINAL_SUMMARY:END -->
