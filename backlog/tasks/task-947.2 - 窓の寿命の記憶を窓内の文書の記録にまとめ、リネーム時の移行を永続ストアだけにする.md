---
id: TASK-947.2
title: 窓の寿命の記憶を窓内の文書の記録にまとめ、リネーム時の移行を永続ストアだけにする
status: Done
assignee: []
created_date: '2026-12-13T12:30:50Z'
updated_date: '2026-12-14T02:33:26Z'
labels:
  - refactor
dependencies:
  - TASK-947.1
parent_task_id: TASK-947
priority: medium
type: task
ordinal: 895000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WindowPresentationMemory の PathKeyedTable 4 つ(スクロール位置 2・表示の側・回転)、NavigationHistory のエントリ、ViewerDocumentPresenter.sourceToggleReturn(⌘U の戻り先)が窓の寿命の値をパスで引くため、リネームのたびに migrate / renameOccurred で移している。sourceToggleReturn は移し忘れていてリネーム後に戻り先が失われる。inode を鍵にする案は、一時ファイルへ書いて差し替える保存で inode が変わるため採らない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 スクロール位置・表示の側・回転・⌘U の戻り先・履歴のエントリが、窓内の文書の記録(参照型)を通して引かれ、リネームでは現在の文書の記録の URL を 1 回書き換えるだけで済む
- [x] #2 WindowPresentationMemory.migrate と NavigationHistory.renameOccurred が無くなる
- [x] #3 リネーム後に ⌘U で元の表示へ戻れる(修正前に落ちるテストがある)
- [x] #4 handleRename が窓の寿命の記憶に対して行う移行は、描画側(947.3 の対象)を除いて無い
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
前提(コード参照): 窓の寿命の記憶は WindowPresentationMemory の PathKeyedTable 4 つ、NavigationHistory の HistoryEntry(file / directory / presentation の URL)、ViewerDocumentPresenter.sourceToggleReturn(pathKey)。handleRename が migratePresentationMemory と sidebar.applyRename(→ renameOccurred)で移している。PathKeyedTable の利用者は WindowPresentationMemory だけ。
1. 新しい型 WindowDocuments(窓ごと、ViewerWindowController が 1 個持つ)と DocumentRecord(参照型。url と照合用の key、位置 2 つ・表示の側・回転)を App/WindowDocuments.swift に置く。入れ物は配列で、record(for:) は探すだけ、recordCreating(for:) は無ければ作る。url を書けるのは WindowDocuments.rename(from:to:) だけ(fileprivate(set))。リネーム先と同じ鍵の別の記録は外す(現在の文書の記録を残す)
2. WindowPresentationMemory は documents を受け取り、表(PathKeyedTable)を持たない。API(scrollPosition / setScrollPosition / displayMode / setSourceSide / rotation / setRotation / restoredDisplayMode)は名前を保つ(ソース走査のテストが呼び出し回数を固定しているため)。migrate を消す。PathKeyedTable は型ごと消す
3. 履歴: HistoryEntry.file を DocumentRecord? にする。directory は記録時に「文書の親」か「固定の URL」かを決める enum で持ち、URL は導出する。HistoryPresentation.file は URL を持たない(file と同じ値なので)。selectionURL は HistoryEntry に移す。等価判定は URL の比較のまま。renameOccurred / deduplicateAdjacentEntries / SidebarNavigator.applyRename / SidebarHistoryController.applyRename を消す。記録の取得は SidebarNavigatorHost.currentDocumentRecord を足して行う
4. ⌘U: sourceToggleReturn を (document: DocumentRecord, mode:) にし、=== で現在の文書の記録と照合する(1 つの枠のまま)
5. handleRename の窓の寿命への移行は documents.rename 1 回だけ(描画側の noteRename は 947.3 で消す)
6. 947.4 の AC に「要求中の URL の置き場を 1 つにする際、DocumentRecord.url との一致をテストで固定する」を足す
テスト: (a) .mmd で 差分→⌘U→リネーム→⌘U が差分へ戻る(修正前に落ちることを実測) (b) A・B を見た後 A を B へリネームすると A の記録が残る (c) リネーム後に記録の url が store.currentURL と一致 (d) 履歴: リネーム後に戻るでリネーム先へ移り、別フォルダーへの移動で directory が文書に追随する
挙動の差: 履歴の隣り合う重複除去を消すため、同じ窓の履歴にあるパスへ上書きリネームしたとき、戻るで同じ文書が 2 段続くことがある(重複除去していたのはこの場合だけ)
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 実装:
- WindowDocuments / DocumentRecord(App/WindowDocuments.swift)を新設。入れ物は配列で、照合は記録が持つ正規化済みの key との比較。url を書けるのは WindowDocuments.rename だけ。一覧の持ち主は ViewerDocumentPresenter(窓ごとに 1 個、外から渡す口なし)
- WindowPresentationMemory は表を持たず、値を DocumentRecord.presentation(DocumentPresentationState)に置く。API 名は保った(ソース走査のテストが呼び出し回数を固定しているため。保存値を読む 3 契機は変えていない)。PathKeyedTable は型ごと削除
- 履歴: HistoryEntry.file を DocumentRecord?、表示ディレクトリを HistoryDirectory(.parentOf(record) / .fixed(URL))、HistoryPresentation.file は URL を持たない。renameOccurred / deduplicateAdjacentEntries / SidebarNavigator.applyRename / SidebarHistoryController.applyRename を削除。隣り合う重複の除去は、move(by:) が今と同じエントリの段を飛ばす形に置き換えた(リネーム時に履歴を書き換えないため)
- ⌘U: sourceToggleReturn を (document: DocumentRecord, mode:) にし === で照合(1 つの枠のまま)
- handleRename の窓の寿命への移行は documentPresenter.documents.rename 1 回(描画側の noteRename は 947.3 の対象)
- 挙動の差: 上書きのリネーム(同じ窓で前に見たパスへ移す)では、移した文書の記録が残り、移し先の古い記録は外れる。かつては値の種類ごとに上書きしたので、移した側に値の無い種類だけ移し先の古い値が残った(WindowPresentationMemoryTests の renameOntoVisitedPathKeepsMovedRecord)
- テスト: DocumentRecordRenameTests(監視のモックからリネームを起こす ViewerWindowControllerFixture.simulateRename を足した)。⌘U の照合だけを修正前のパス比較へ一時的に戻すと sourceToggleReturnSurvivesRename が DocumentRecordRenameTests.swift:34 の displayMode == .diff で落ちることを実測し、戻した
- responsibility-reviewer: Medium 1(表示の値が DocumentRecord の公開プロパティ)→ DocumentPresentationState 1 つにまとめた。Low 2(読むだけで記録が増える)→ recordCurrentDocument() メソッドにした。Low 3(presenter が一覧を 2 経路で持つ)→ 一覧の持ち主を presenter にして解消
- 検証(実測): swift test --skip PDF 2079 件 passed(known issue 1)、--filter PDF 103 件 passed。xcodebuild build 成功。swiftlint ベースライン差分なし(新しい identifier_name 警告は case 名を変えて解消)。check-type-group-size: ViewerWindowController 975 行(恒久例外を 973→975 に更新、理由を追記)
- native-app-design.md: WindowDocuments / DocumentRecord の行を新設(PathKeyedTable の行を置換)、WindowPresentationMemory・NavigationHistory・ViewerDocumentPresenter の行を更新
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
窓の生存期間だけの記憶(スクロール位置・表示の側・回転・戻る/進む履歴・⌘U の戻り先)を、パスの表ではなく窓内の文書の記録(DocumentRecord)で引く形にした。リネームでは WindowDocuments.rename が記録の URL を 1 回書き換えるだけで、WindowPresentationMemory.migrate・NavigationHistory.renameOccurred・PathKeyedTable を削除した。⌘U の戻り先がリネームで失われていた不具合も同時に直った(修正前に落ちるテストを確認済み)。
<!-- SECTION:FINAL_SUMMARY:END -->
