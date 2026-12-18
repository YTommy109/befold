---
id: TASK-945.2
title: 窓ごとのライブ値＋アプリ全体の保存値を 1 つの汎用型で表す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-13T04:04:52Z'
updated_date: '2026-12-13T05:38:25Z'
labels: []
dependencies:
  - TASK-945.1
parent_task_id: TASK-945
priority: medium
type: task
ordinal: 890000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 2 段目。ADR 0002 の形を持つ 5 設定(サイドバー表示 4 値 = SidebarDisplayDefaults、見出しジャンプ = HeadingJumpLevelDefaults、行番号 = ShowLineNumbersSetting、サイドバーの開閉 = SidebarStateStore、窓の大きさ = WindowFrameStore)が別々の実装になっている。違い: 書き込み専用プロトコルで生きている窓の再読込を防ぐのは 2 つだけ / 行番号は変更のたびに書き、開閉と窓の大きさは利用者の操作時だけ書く / 窓の大きさは窓の種類ごとに保存値を持つ / タブの継承(SidebarInheritance.Seed)はサイドバー系だけ。これを 1 つの汎用型(保存値の読み出しは窓の生成時に 1 回、書き込みは記録口だけ)にまとめる。差分のオン・オフは保存値を持たない設計(TASK-941)なので対象外。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 生きている窓が保存値を読み直さないことが型で保証されている(記録口は書き込み専用)
- [x] #2 ViewerWindowDependencies.settingsStorage を撤去し、行番号の出発点はほかの窓の設定と同じく汎用型のストアから受け取る（束に生の KeyValueStorage を置かない。TASK-945.1 の責務レビューからの申し送り）
- [x] #3 5 設定の保存値がすべて WindowDefault を通り、窓へは共通の WindowDefaultBinding（出発点 + 書き込み専用の記録口）で渡る（サイドバー表示 4 値は 4 つの WindowDefault の合成）
- [x] #4 窓の種類ごとの保存値（窓の大きさ）は種類ごとの WindowDefault で表し、タブの継承は窓の生成時の優先順位（ViewerWindowOpenPolicy）として保存値と並べて表す
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
設計: .tmp/task-945.2-design.md（/review-design 済み）
1. BefoldKit/WindowDefault.swift: WindowDefaultRecording<Value>（クラス制約・書き込み専用）、WindowDefaultBinding<Value>（initialValue + recording）、WindowDefault<Value: Equatable & Sendable>（WindowDefaultSetting のキーだけ受け取る。起動時に 1 回読んでキャッシュ、record は同値を書かない、binding() は窓の生成ごとに作る）。ライブ値は扱わない
2. 見出しジャンプ: HeadingJumpLevelDefaults / HeadingJumpLevelRecording / HeadingJumpLevelBinding を削除し WindowDefault<HeadingJumpLevels>。ViewerRenderer は (any WindowDefaultRecording<HeadingJumpLevels>)? を weak で持つ
3. サイドバー表示 4 値: 4 つの WindowDefault を束ねる薄い SidebarDisplayDefaults が WindowDefaultRecording<SidebarDisplaySettings> に準拠し binding() を作る。Recording / Providing プロトコルは削除、SidebarNavigator.init は binding を受ける。4 キーを 1 つの WindowDefault に詰める（closure/codec）案は範囲検査を迂回するので採らない
4. 行番号: AppStores.lineNumbers: WindowDefault<Bool>。ShowLineNumbersSetting.init(binding:)。ViewerStore.init(lineNumbers:) を必須の先頭引数。ViewerWindowDependencies.settingsStorage を lineNumbers に置き換える（AC #4）。applyOverride / suppressPersistence は 945.3 の対象なので残す
5. サイドバー開閉: SidebarStateStore を削除し WindowDefault<Bool>。makeSidebarSplit は記録口だけを受ける
6. 窓の大きさ: WindowFrameStore は種類ごとの WindowDefault<String?> を返す薄い型。束には入れない（TASK-583）
7. タブの継承は ViewerWindowOpenPolicy の優先順位のまま、保存値の側に savedValue を渡す
8. テスト: WindowDefaultTests（未設定・記録・同値スキップの書き込み回数・binding の initialValue が後の記録で変わらない・別 binding が記録後の値から始まる）。5 設定それぞれ「窓 A の記録 → 同じ依存から作った窓 B が A の値から始まる」を確認し、無いもの（行番号）を足す。修正を戻すと落ちることを実測
9. 文書: native-app-design.md・viewer-ui.md・ADR 0002 の型名、SharedDependencyDefaultsTests、check-doc-symbols の引用
10. 挙動の変化（キャッシュ化）: 開閉・窓の大きさ・行番号は窓を開くたびの読み直しをやめる。起動中の defaults write は次の窓に効かない
11. push 前に 'any X<…>?' を grep（CI の Xcode 26.6 が拒否する）
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装（2026-12-13）:
- BefoldKit/WindowDefault.swift に WindowDefaultRecording / WindowDefaultBinding / WindowDefault を置いた。見出しジャンプ・サイドバー開閉・行番号は WindowDefault をそのまま使い、サイドバー表示 4 値（SidebarDisplayDefaults）と窓の大きさ（WindowFrameStore）は WindowDefault を組み合わせる。HeadingJumpLevelDefaults / HeadingJumpLevelRecording / HeadingJumpLevelBinding / SidebarStateStore / SidebarDisplayDefaultsRecording / Providing を削除
- ViewerWindowDependencies.settingsStorage を撤去し lineNumbers / sidebarCollapsed（WindowDefault<Bool>）に置き換えた（AC #2）
- WindowFrameStore は既存の API（recordUserAdjustedFrame / lastUserAdjustedFrameDescriptor）を残し、中身を種類ごとの WindowDefault にした。呼び出し側とテストを動かさずに済むため
- 挙動の変化: 開閉・窓の大きさ・行番号も起動時に 1 回読んで覚える形に揃えた。WindowFrameStoreTests の 2 件は『store を作った後に storage へ書く』順だったため、書いてから作る順へ直した（守りたいのは起動時に既存キーを読むこと）
- テストのフィクスチャ（MockedViewerWindowManager）は窓の ViewerStore を束の lineNumbers から作るよう変更し、fixture.sidebarCollapsed は束の WindowDefault を返す（別インスタンスでは覚えた値が窓に届かない）
- 検証: swift test --skip PDF 2058 件成功、CLI 83 件成功。xcodegen + xcodebuild 成功。swiftlint の main との差分 0。check-setting-keys / doc-symbols / doc-citations OK
- 修正を戻すと落ちる実測: (1) record で savedValue を更新しない → WindowDefaultTests の binding テスト、WindowDefaultIntegrationTests、ViewerWindowManagerTests の開閉・寸法の 4 件など計 6 テストが失敗 (2) 同値スキップを外す → 『保存値と同じ値の記録は書き込まない』が失敗
- 文書: native-app-design.md（WindowDefault の行を追加、SidebarDisplayDefaults / 開閉 / ShowLineNumbersSetting の行を更新）、viewer-ui.md、ADR 0002 の型名を更新。yomiyasu 済み

責務レビュー（responsibility-reviewer）: High なし。
- Medium『WindowDefault は生成時に 1 回読んで覚えるので、同じキーで 2 つ目を作ると黙ってずれる』→ scripts/check-setting-keys.sh に (e) を追加。本番コードで WindowDefault / SidebarDisplayDefaults / WindowFrameStore を作れるのは AppStores と組み合わせる 2 型だけ（self-test 付き、本番ファイルに違反行を足して検知することを実測）
- Low『束の命名の不揃い』→ lineNumbers / sidebarCollapsed を lineNumberDefaults / sidebarCollapseDefaults に改名（headingJumpLevelDefaults・displayDefaults と同じ接尾辞）
- Low『WindowDefault.swift に公開型 3 つ』→ 見送り。3 型は組で使う小さい型（計 60 行余り）で、分けても読む場所が増えるだけのため
改名後も swift test --skip PDF 2058 件成功
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
窓の設定の保存値を BefoldKit の WindowDefault（出発点 + 書き込み専用の記録口を窓ごとに作る）で表し、5 設定をすべてこれに通した。見出しジャンプ・開閉・行番号は WindowDefault をそのまま、サイドバー表示 4 値と窓の大きさは組み合わせで表す。専用の型 6 つを削除し、ViewerWindowDependencies から生の settingsStorage を撤去した。保存値は起動時に 1 回読んで覚える形に揃え、同じキーで 2 つ作らないことを check-setting-keys.sh (e) で止める。
<!-- SECTION:FINAL_SUMMARY:END -->
