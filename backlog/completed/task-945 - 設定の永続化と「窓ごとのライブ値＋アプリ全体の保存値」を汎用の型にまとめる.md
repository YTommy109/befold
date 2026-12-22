---
id: TASK-945
title: 設定の永続化と「窓ごとのライブ値＋アプリ全体の保存値」を汎用の型にまとめる
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T01:31:44Z'
updated_date: '2026-12-13T07:17:17Z'
labels:
  - refactor
  - design-audit
dependencies:
  - TASK-944
documentation:
  - docs/adr/0002-presentation-state-and-capabilities.md
  - docs/adr/0010-window-frame-app-wide-default.md
  - .claude/rules/userdefaults.md
priority: medium
type: task
ordinal: 872000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で挙がった指摘。設定を足すたびにストアを 1 つずつ手書きしてきた結果、同じ形の設定が別々の実装になっている。

- UserDefaults を読み書きする型が約 15 個あり、命名は Preference / Defaults / Store / Setting の 4 系統に割れている（`AppStores` ほか）。`register(defaults:)` は 0 件で、既定値は各 init に散らばっている
- 「未設定と false を区別する」書き方が 3 通りある（`CsvNumberFormatPreference`、`SidebarStateStore`、`HeadingJumpLevelDefaults`）
- ADR 0002 の「窓ごとのライブ値＋アプリ全体の保存値」の形が、`SidebarDisplayDefaults`、`HeadingJumpLevelDefaults`、`ShowLineNumbersSetting`、`SidebarStateStore`、`WindowFrameStore` でそれぞれ別の実装になっている。`ShowLineNumbersSetting` は `ViewerStore.init` が UserDefaults を直接読み、`AppStores` を経由しない
- CLI の一時的な上書きの表し方が `suppressPersistence` と `applyCLIOverride` の 2 通りある。表示オプションを窓へ当てる経路も、窓の生成時の引数・既存の窓・フォルダーの窓の 3 本ある（#413 では片方でフラグが黙って捨てられた）
- 廃止キー（`AppStores.retiredDisplayStateKeys` の 7 本）と `BookmarkStore.migrateIfNeeded` の移行処理が別々にあり、スキーマ版数は無い
- `ZoomStore` のファイル単位の保存は、上限も掃除も無く増え続ける
- `ViewerSplitViewController` は AppKit 内部のキー名に依存し、`UserDefaults.standard` を直接読む
- テスト用の `InMemoryUserDefaults` は UserDefaults のサブクラスで、型付きセッターまで override している。`makeIsolatedDefaults(prefix:)` の prefix は使われていない

窓が 2 種類ある状態のまま共通化すると適用経路を二重に作ることになるため、TASK-944 の後に行う。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 設定は型付きのキー定義（キー・既定値・スコープ）として 1 か所で宣言され、読み書きと未設定の扱いは 1 つの実装を通る
- [x] #2 窓ごとのライブ値＋アプリ全体の保存値を持つ設定が、すべて同じ汎用の型で表される
- [x] #3 CLI の一時的な上書きは 1 つの値（CLIDisplayOverrides）で表され、窓の種類を問わず、新しい窓には init、既存の窓には ViewerDisplayOptionsApplier で 1 回だけ当たる
- [x] #4 廃止キーの削除と BookmarkStore の移行が、スキーマ版数を持つ 1 本の移行表で行われる
- [x] #5 ファイル単位で保存する値（ZoomStore）に件数の上限がある
- [x] #6 テストはストアが依存する小さなキー値プロトコルの辞書実装を使い、UserDefaults のサブクラスを使わない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-13 棚卸し(Explore による調査)の要点と、説明からの訂正:
- 適用経路は 3 本でなく 2 つの仕組み(makeController の init 引数 / ViewerDisplayOptionsApplier.apply を 3 か所から)。新しいフォルダーの窓は両方を通り二重適用になっている
- 未設定の区別は 6 通り以上(CsvNumberFormat の as? Bool、SidebarStateStore の object != nil、HeadingJumpLevel の nil と空配列、CodeFont の as? Double、PathListDefaults.hasStoredValue、RecentRepositories の absent/corrupted)。行番号・検索オプション・サイドバーの Bool は区別しない
- WindowFrameStore の保存値は窓の種類ごと(2 キー)。差分のオン・オフは保存値を持たない設計(TASK-941)で汎用型の対象外
- 説明に無い保存: HostedPanelWindowController の setFrameAutosaveName(BookmarkManagerWindow / SettingsWindow)、CLI が suiteName の UserDefaults で BookmarkStore を書く、PathKeyedTable(メモリ)にも上限が無い
- register(defaults:) 0 件、スキーマ版数なし、ZoomStore 上限なし、InMemoryUserDefaults の記述は説明どおり
分割: 945.1(キー定義とキー値プロトコル、テストの辞書実装 = AC#1/#6)→ 945.2(汎用のライブ値＋保存値 = AC#2)→ 945.3(CLI 上書きと適用経路 = AC#3)。945.4(移行表 = AC#4)と 945.5(ズームの上限 = AC#5)は 945.1 の後なら独立。

2026-12-13 親の締め: サブタスク 945.1〜945.5 はすべて Done。AC#3 は 945.3 の AC#3 に合わせて書き換えた。元は「1 本の経路」だったが、生成の順序の制約で新しい窓は init、既存の窓は ViewerDisplayOptionsApplier の 2 入口になっている。代わりに、上書きを 1 つの値で表し、どの窓にも 1 回だけ当てる形で保証する(二重適用は FolderWindowCLIOptionsTests が落とす)。
裏付け(実測): check-setting-keys.sh が通る(直の読み書き・キー名の重複・WindowDefault の生成場所・移行の順序)。WindowDefault を作るのは AppStores / SidebarDisplayDefaults / WindowFrameStore だけ。suppressPersistence は 0 件。テストに UserDefaults のサブクラスは無い。UserDefaults.standard を使うテストは HostedPanelWindowControllerTests(AppKit の setFrameAutosaveName が書く値)と BookmarkStoreTests(本番の領域を汚さないことの確認)だけで、どちらもストアの依存ではない。swift test --skip PDF は 2074 件が通った(945.5 の時点)。
説明にあった ViewerSplitViewController の AppKit 内部キーへの依存は AC に入れていない。check-setting-keys.sh の許可一覧に理由付きで残っている(AppKit が書く値の有無を見るだけ)。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
設定の永続化を、型付きのキー定義(SettingKey / SettingKeys)と 3 操作の KeyValueStorage に通した(945.1)。窓ごとのライブ値＋保存値を WindowDefault 1 つで表した(945.2)。CLI の上書きを CLIDisplayOverrides 1 つにまとめ、窓へ 1 回だけ当てる形にした(945.3)。廃止キーの削除とブックマークの移行を版数付きの SettingsMigration にまとめた(945.4)。ファイルごとのズーム倍率に 500 件の上限を付けた(945.5)。直の読み書き・キーの重複・WindowDefault の生成場所・移行の順序は check-setting-keys.sh が pre-commit と CI で落とす。
<!-- SECTION:FINAL_SUMMARY:END -->
