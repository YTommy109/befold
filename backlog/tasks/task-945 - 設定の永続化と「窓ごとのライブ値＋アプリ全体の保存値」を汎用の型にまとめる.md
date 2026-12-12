---
id: TASK-945
title: 設定の永続化と「窓ごとのライブ値＋アプリ全体の保存値」を汎用の型にまとめる
status: To Do
assignee: []
created_date: '2026-12-12T01:31:44Z'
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
- [ ] #1 設定は型付きのキー定義（キー・既定値・スコープ）として 1 か所で宣言され、読み書きと未設定の扱いは 1 つの実装を通る
- [ ] #2 窓ごとのライブ値＋アプリ全体の保存値を持つ設定が、すべて同じ汎用の型で表される
- [ ] #3 CLI の一時的な上書きと表示オプションの適用が、窓の種類と生成時か既存かを問わず 1 本の経路を通る
- [ ] #4 廃止キーの削除と BookmarkStore の移行が、スキーマ版数を持つ 1 本の移行表で行われる
- [ ] #5 ファイル単位で保存する値（ZoomStore）に件数の上限がある
- [ ] #6 テストはストアが依存する小さなキー値プロトコルの辞書実装を使い、UserDefaults のサブクラスを使わない
<!-- AC:END -->
