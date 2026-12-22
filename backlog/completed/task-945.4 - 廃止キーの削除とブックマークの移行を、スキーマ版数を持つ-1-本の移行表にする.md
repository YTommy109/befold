---
id: TASK-945.4
title: 廃止キーの削除とブックマークの移行を、スキーマ版数を持つ 1 本の移行表にする
status: Done
assignee:
  - '@claude'
created_date: '2026-12-13T04:04:58Z'
updated_date: '2026-12-13T06:46:08Z'
labels: []
dependencies:
  - TASK-945.1
parent_task_id: TASK-945
priority: low
type: task
ordinal: 892000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 4 段目。AppStores.retiredDisplayStateKeys(7 本)は起動のたびに削除し、BookmarkStore.migrateIfNeeded は init のたびに BookmarkedPaths の変換と hasManualOrder の付与を行う。スキーマ版数は無い。.claude/rules/userdefaults.md の規則(defer で removeObject、3 ケースのテスト)を移行表の上で満たす。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 移行は版数を持つ 1 本の表で行われ、済んだ版は再実行しない
- [x] #2 廃止キー 7 本の削除とブックマークの移行が表へ移っている
- [x] #3 旧値あり・なし・移行済みの 3 ケースのテストがある
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. BefoldKit に SettingsMigration(enum)を置く。steps は配列で、添字+1 が版数。SettingKeys に settingsSchemaVersion(AppSetting<Int>, 既定 0, キー SettingsSchemaVersion)を足し、SettingKey に .int を足す。run(on:) は保存済み版数より後の段だけを順に実行し、最後に steps.count を書く
2. 版 1 = 廃止キー 7 本の削除(一覧を AppStores から SettingsMigration.retiredKeys へ移す)。版 2 = BookmarkStore.migrateIfNeeded の中身(BookmarkedPaths の変換・hasManualOrder の付与・旧キーの defer 削除)をそのまま移す
3. 呼び出しは AppStores.init の先頭と CLI の bookmarkStore 生成直前の 2 か所。BookmarkStore.init からは移行を外す(CLI は GUI 未起動時に同じ領域へ書くため、CLI 側にも必要)
4. scripts/check-setting-keys.sh の (c) と ACCESS_ALLOWED を新しい置き場に合わせる
5. テスト: RetiredDisplayStateKeysTests と BookmarkStoreMigrationTests を SettingsMigration.run 経由に書き換え、版数の 3 ケース(版 0 で旧値あり→移行して版を最新に／旧値なし→他キーに触れず版だけ書く／版が最新→段を実行しない)を足す
6. 既知の限界: 移行済みの利用者が TASK-620.3 より前の版へ戻して印の無い Bookmarks を書くと、再び新版へ上げても並べ直さない。ダウングレードは想定外として受け入れる

7. (review-design 項目 5) 移行を BookmarkStore.init から外すと順序が構造で守られなくなるため、AppStores(storage:) を通すと旧ブックマークが移行済みで読めるテストを足す。CLI は static 初期化クロージャ内で run → BookmarkStore の順に書く
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
方針: BefoldKit の SettingsMigration(enum)に steps 配列を置き、添字+1 を版数とする。済んだ版は SettingsSchemaVersion(AppSetting<Int>)に記録し、後の段だけを 1 度ずつ実行する。版 1 = 廃止キー 7 本の削除(AppStores から移設)、版 2 = BookmarkStore.migrateIfNeeded の中身(BookmarkedPaths の変換・hasManualOrder の付与・旧キーの defer 削除)。呼び出しは AppStores.init と CLI の bookmarkStore 初期化クロージャの 2 か所(CLI は本体未起動時に同じ領域へ書くため必要)。表を BefoldKit に置いたのは CLI からも呼ぶため。

移行の可否(.claude/rules/userdefaults.md): 読み手が消えたキーはない。旧キーは従来どおり版 1 で削除(移行しない)、BookmarkedPaths は版 2 で移行して削除。挙動の変化: (1) 移行後に TASK-620.3 より前の版へ戻して印の無い Bookmarks を書かれると、新版へ戻しても並べ直さない(以前は毎起動で並べ直していた)。ダウングレードは想定外として受け入れ、native-app-design.md を書き換えた。(2) CLI の --bookmark(本体未起動)でも廃止キー削除と版数の書き込みが走る。害はない。

担保: 廃止キー一覧は凍結(足しても版 1 済みの利用者に届かない)。listsExactlyTheRetiredKeys のコメントと userdefaults.md に『新しい段を末尾に足す』と明記。check-setting-keys.sh (c) は retired*Keys という名前の配列をすべて拾うよう広げ、2 つ目の一覧の衝突を self-test に追加。responsibility-reviewer の Low 指摘(移行の前置きが呼び手の約束のみ)を受け、(f)『BookmarkStore(storage: を作るファイルは SettingsMigration.run(on: も呼ぶ』を追加。CLI の前置きを外すと exit=1 で落ちることを実測。

検証: swift test --skip PDF 2067 件 pass(known issue 1 件は既存)、--filter PDF 103 件 pass、xcodebuild BUILD SUCCEEDED、swiftlint は origin/main 比で新規ゼロ(ViewerWindowController init の 50→54 行は本タスク外、先行コミット 945.3 由来)。修正を戻す実測: AppStores の run 呼び出しを外す→『AppStores を作ると、ブックマークは移行済みの値で読める』が失敗、版数を読まず 0 扱い→『版が最新: どの段も走らない』『版 1 まで済み: 版 2 の段だけが走る』が失敗。戻すと 5 件 pass。native-app-design.md に SettingsMigration の行とモジュールツリーを追加、BookmarkStore 行を更新。ADR 0010 の参照先を更新。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
廃止キー 7 本の削除とブックマークの移行を、BefoldKit の SettingsMigration(版数付きの 1 本の表)へまとめた。済んだ版は SettingsSchemaVersion に記録し再実行しない。GUI(AppStores)と CLI の 2 か所でストアより先に呼び、その順序は check-setting-keys.sh (f) が検査する。版数・段の順序・AppStores 経由の移行を SettingsMigrationTests 5 件で担保し、既存の移行テスト(旧値あり/なし/移行済み)は表経由へ書き換えた。既知の限界: 移行後のダウングレードで印の落ちたブックマークは並べ直さない。
<!-- SECTION:FINAL_SUMMARY:END -->
