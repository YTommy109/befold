---
id: TASK-945.3
title: CLI の一時的な上書きと表示オプションの適用を 1 本の経路にする
status: Done
assignee:
  - '@claude'
created_date: '2026-12-13T04:04:55Z'
updated_date: '2026-12-13T06:17:53Z'
labels: []
dependencies:
  - TASK-945.2
parent_task_id: TASK-945
priority: medium
type: task
ordinal: 891000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 3 段目。CLI の上書きの表し方が ShowLineNumbersSetting.applyOverride(suppressPersistence)、SidebarDisplayState.applyCLIOverride、SidebarDisplayOverrides、ViewerSplitViewController.setSidebarCollapsed、CLIDisplayOverrides と分かれている。適用経路は ViewerWindowController.init の引数(makeController)と ViewerDisplayOptionsApplier.apply(3 か所から呼ぶ)の 2 つで、新しいフォルダーの窓には両方が当たり二重適用になっている(DocumentlessWindows.openFolder)。古いコメント(SidebarCollapsible の --sidebar の説明、CLIOpenOptions.hasDocumentOnlyOptions が指す存在しない apply(_:toFolderWindow:))も直す。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 二重適用が戻ったら落ちるテストがある
- [x] #2 CLI の上書きは CLIDisplayOverrides 1 つで表し、どの記録口も通らない。保存値へ書くのは WindowDefault の記録口だけで、書くのは利用者が変えたキーだけ
- [x] #3 表示オプションは新しい窓には init、既存の窓には ViewerDisplayOptionsApplier で当たり、どの窓にも 1 回だけ当たる（openFolder の二重適用をなくす）
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
設計: .tmp/task-945.3-design.md（/review-design 済み）
1. CLIDisplayOverrides に sortOrder / showHiddenFiles / showLineNumbers / showSidebar を足し、CLIOpenOptions から 1 回だけ作る。ViewerWindowController.init の上書き引数は cliOverrides 1 つに（initialSortOrder / initialShowHiddenFiles / showLineNumbersOverride を削除）。SidebarDisplayOverrides は cliOverrides から作るだけにし、未使用の layoutMode / showChangedFilesOnly を削除
2. 窓へは 1 回だけ当てる。新しい窓は init、既存の窓は ViewerDisplayOptionsApplier。openFolder の新しい窓の分岐からは applier を呼ばない。init の比較基準の適用を guard let fileURL の前へ移す（文書の無い窓にも当たるように）
3. 開閉の優先順位（CLI > フォルダーの強制表示）を ViewerWindowOpenPolicy の 1 関数にし、新しい窓と applier の両方で使う。applier の並び順も今の値と違うときだけ当てる
4. サイドバーの保存値は変更 1 つ・キー 1 つだけ記録する。SidebarDisplayDefaults.binding() はキーごとの WindowDefaultBinding 4 つを束ねた SidebarDisplayBinding を返し、record(_ change:, in:) がそのキーだけ書く（実測した漏れの修正）
5. ShowLineNumbersSetting の suppressPersistence フラグをやめ、利用者の set だけが記録口を呼ぶ形にする
6. テスト: (a) --sort 付きの新しいフォルダーの窓で一覧の取得が 1 回（修正前に赤を確認）(b) --sort で開いた窓（新規・既存）で不可視ファイルを切り替えても保存値の並び順は変わらない (c) 新しいフォルダーの窓に --compare が当たる
7. 古いコメント 2 つ（SidebarCollapsible の説明、hasDocumentOnlyOptions の参照先）を直す
8. 型グループの例外表（ViewerWindowController）を実測へ更新。文書（native-app-design.md）を更新
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装（2026-12-13）:
- 調査で CLI の値が保存値へ漏れる不具合を実測した（--sort で開いた窓で不可視ファイルを切り替えると、保存値の並び順まで書かれる。新しい窓・既存の窓の両方）。原因は SidebarListingCoordinator がライブ値 4 つをまとめて記録していたこと。SidebarDisplayDefaults.binding() をキーごとの WindowDefaultBinding を束ねた SidebarDisplayBinding にし、record(_ change:, in:) で変えたキーだけを書く形にした
- CLIDisplayOverrides に sortOrder / showHiddenFiles / showLineNumbers / showSidebar を足し、ViewerWindowController.init の上書き引数を cliOverrides 1 つにした
- openFolder の新しい窓への二重適用を削除。新しいフォルダーの窓の --compare は二重適用の 2 回目でしか当たっていなかったため、init が文書の無い窓にも比較基準を当てるようにした（/review-design で発見）
- 開閉の優先順位を ViewerWindowOpenPolicy.requestedSidebarCollapsed に共有（新しい窓と applier）
- ShowLineNumbersSetting の suppressPersistence フラグを撤去。利用者の set だけが記録口を呼ぶ
- 計画から外したもの: SidebarDisplayOverrides の未使用の layoutMode / showChangedFilesOnly は削除しなかった。4 値すべてを運ぶのは doc コメントと SidebarDisplayOverridesTests が決めている意図（タブの引き継ぎ）で、このタスクの論点ではないため。applier の並び順の比較もしない（--sort の指定は取り直しの要求として扱う、今の挙動のまま）
- 二重適用はテストから外に見えないため、一覧の取得回数を SidebarListingCoordinator.requestCount / SidebarNavigator.listingRequestCount として公開した（SidebarNavigator の型グループ例外を 406 → 410 に更新、理由を追記）
- 修正を戻すと落ちる実測: (1) openFolder の新しい窓へ applier を戻す → 『新しいフォルダーの窓は --sort 付きでも一覧を 1 回だけ取る』が失敗（2 回） (2) 4 値をまとめて記録する形に戻す → 漏れのテスト 2 件が失敗 (3) 文書の無い窓の比較基準の適用を外す → 『新しいフォルダーの窓に --compare が当たる』が失敗
- 検証: swift test --skip PDF 2062 件成功、CLI 83 件成功。xcodegen + xcodebuild 成功。swiftlint の main との差分 0。check-type-group-size / check-setting-keys / doc-symbols / doc-citations OK
- 文書: native-app-design.md（CLIDisplayOverrides の行を追加、applier・SidebarDisplayDefaults・ShowLineNumbersSetting の行を更新）。yomiyasu 済み

責務レビュー（responsibility-reviewer）: High なし。
- Medium『listing へ渡す SidebarDisplayBinding が initialValue を読めるので、読み取りを持たない記録口という担保が弱まった』→ SidebarDisplayRecorder（記録だけを持つ）を分け、SidebarDisplayBinding は initialValue と recorder の組にした。listing へは recorder だけを渡す
- Low『SidebarDisplayDefaults.record(_:) は本体から呼ばれない』→ テスト支援（SidebarDisplayDefaultsTestSupport）の extension へ移し、recorder 経由で書く形にした
- Low『テスト用の公開口の doc』→ requestCount / listingRequestCount に『本番コードは読まない』を明記
対応後も swift test --skip PDF 2062 件成功、xcodebuild 成功、swiftlint の main との差分 0
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
CLI のこの起動限りの上書きを CLIDisplayOverrides 1 つにまとめ、新しい窓は init、既存の窓は ViewerDisplayOptionsApplier で 1 回だけ当てる形にした（openFolder の二重適用を削除し、文書の無い窓にも比較基準を init で当てる）。調査で見つけた『CLI の上書きが保存値へ漏れる』不具合を、サイドバーの記録を変えたキーだけにする形（SidebarDisplayRecorder）で直した。行番号の suppressPersistence フラグを撤去した。
<!-- SECTION:FINAL_SUMMARY:END -->
