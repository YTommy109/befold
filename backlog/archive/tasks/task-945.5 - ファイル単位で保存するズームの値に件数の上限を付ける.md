---
id: TASK-945.5
title: ファイル単位で保存するズームの値に件数の上限を付ける
status: Done
assignee:
  - '@claude'
created_date: '2026-12-13T04:05:01Z'
updated_date: '2026-12-13T07:01:18Z'
labels: []
dependencies:
  - TASK-945.1
parent_task_id: TASK-945
priority: low
type: task
ordinal: 893000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 5 段目。ZoomStore は ViewerZoomLevels に [正規化パス: Double] を上限も掃除も無く溜める(PathKeyedDictionary、利用者は ZoomStore だけ)。上限の件数と、古いものを消す基準は設計時に決める。メモリ上の PathKeyedTable(WindowPresentationMemory)も上限が無いが、窓の寿命で消えるので対象にするかは設計で判断する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 保存するズームの値に件数の上限があり、超えたら決めた基準で古いものから消える
- [x] #2 上限を超えたときの挙動を確かめるテストがある
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
前提(実測): ViewerZoomLevels は [path: Double] の辞書で順序を持たない(SettingKeys+App.swift の viewerZoomLevels)。インストール版の保存件数は 2 件(defaults export com.degino.befold)。PathKeyedDictionary の利用者は ZoomStore だけ。
単純化の検討: 「古いもの」は今の形では定義できない(辞書に順序が無い)ため、保存形式の変更は避けられない。順序だけを別キーに持つ案は 2 キーの整合を常に保つ必要があり、却下。
1. 新キー ViewerZoomHistory = [PathKeyedEntry<Double>] を JSON で保存(新しい順)。キー宣言と PathKeyedEntry は移行表から書けるよう BefoldKit に置く。旧キーは legacyViewerZoomLevels として残す
2. PathKeyedDictionary に必須引数 limit を足す。setValue は先頭へ移して limit で切り詰める。migrateValue は旧エントリを消し、新パスで先頭へ(新パスの既存値は置き換え)
3. 「古い」= 最後に倍率を書いた時刻が古い。読み取りでは並びを変えない(開くたびに defaults を書かないため)
4. 上限は ZoomStore.maximumCount = 500(実測 2 件。1 件 100B 程度で 50KB 以下)。テストは小さい上限を注入する
5. SettingsMigration に版 3 を末尾追加: 旧辞書をパス順に並べて新キーへ写し、defer で旧キーを消す。新キーがあれば写さない。上限超過分は次の書き込みで落ちる
6. PathKeyedTable(WindowPresentationMemory)は対象外: メモリ上で窓の寿命で消え、窓 1 つで開くファイル数が上限になる
7. テスト: 上限超過で最古が消える / 書き直しで先頭へ戻る / 移行の 3 ケース。退避を外すと落ちることを確認
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
設計レビュー(/review-design)の結果: 10 項目とも設計変更は不要。読み書きは ZoomStore → PathKeyedDictionary を必ず通る(setZoom の呼び手は ViewerDocumentPresenter.recordZoomChange と DocumentCommandController、migrateZoom は ViewerWindowController+FileNavigation)。AppStores は SettingsMigration.run を ZoomStore の生成より先に呼ぶ。旧キー名 "ViewerZoomLevels" のリテラルは RetiredDisplayStateKeysTests にしか無い(版 1 が触らない任意のキーとして使っているだけなので、そのまま残す)。
旧キーの扱い: 移行する(版 3。旧辞書をパス順に並べて ViewerZoomHistory へ写し、旧キーは defer で消す)。
PathKeyedTable(WindowPresentationMemory)は対象外: メモリ上の表で窓と一緒に消え、件数は窓 1 つで開くファイルの数を超えない。
検証: 関連テスト 29 件と全体の swift test --skip PDF(2074 件)が通った。xcodebuild は BUILD SUCCEEDED。check-setting-keys.sh も通った。swiftlint は origin/main と比べて新規の違反が 0 件。ViewerWindowController の init の行数だけ 50 → 54 と差が出たが、このタスクでは触っておらず、ブランチの既存コミットによる差。PathKeyedDictionary の切り詰め(prefix(limit))を外すと 4 件が落ちることを確かめた: PathKeyedDictionaryTests の上限・書き直し・rename の 3 件と、ZoomStoreTests の上限 1 件。
責務レビュー(responsibility-reviewer)では Low が 2 件出て、どちらも直した: PathKeyedEntry を SettingKey.swift から独立したファイルへ移した。PathKeyedTable の doc に書いた分離の根拠を、上限と並びの差に合わせて書き直した。PathKeyedDictionary の改名(並びと上限を持つようになったので名前とずれる)は見送った。呼び手が ZoomStore だけで、doc に上限と並びを書いてあるため。
文書: native-app-design.md(SettingsMigration の版 3、ZoomStore、PathKeyedTable、モジュールツリー)と rules/product-code.md(一本化の表)を更新し、yomiyasu で推敲した。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ファイル単位のズーム倍率の保存に 500 件の上限を付けた。保存形式を、順序の無い辞書 ViewerZoomLevels から、新しく書いた順の配列 ViewerZoomHistory(JSON)へ替えた。上限を超えると、最後に倍率を変えた時刻が最も古いファイルから消える。読み取りでは並びを変えない。上限は PathKeyedDictionary の必須引数にしたので、上限の無い表は作れない。旧形式は SettingsMigration の版 3 で写し、旧キーは消す。
<!-- SECTION:FINAL_SUMMARY:END -->
