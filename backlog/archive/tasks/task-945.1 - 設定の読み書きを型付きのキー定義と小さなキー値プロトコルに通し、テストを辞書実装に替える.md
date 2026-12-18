---
id: TASK-945.1
title: 設定の読み書きを型付きのキー定義と小さなキー値プロトコルに通し、テストを辞書実装に替える
status: Done
assignee:
  - '@claude'
created_date: '2026-12-13T04:04:49Z'
updated_date: '2026-12-13T04:37:10Z'
labels: []
dependencies: []
parent_task_id: TASK-945
priority: medium
type: task
ordinal: 889000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 1 段目。UserDefaults を読み書きする型(SessionStore / RecentDocumentsStore / RecentRepositoriesStore / BookmarkStore / SidebarDisplayDefaults / HeadingJumpLevelDefaults / ShowLineNumbersSetting / SidebarStateStore / WindowFrameStore / DiffDisplayPreference / FindOptionsPreference / CodeFontPreference / CsvNumberFormatPreference / ZoomStore / UpdateChannel)の読み書きを、キー・既定値・スコープを持つ型付きのキー定義と、ストアが依存する小さなキー値プロトコル越しに行う形へ揃える。未設定の扱い(現状 6 通り以上: as? Bool、object != nil、nil と空配列、as? Double と nil で remove、PathListDefaults.hasStoredValue、RecentRepositoriesStore の absent/corrupted)を 1 つの実装へ寄せる。テスト用の InMemoryUserDefaults(UserDefaults のサブクラス、型付きセッターまで override)をプロトコルの辞書実装に替え、makeIsolatedDefaults を使う約 80 ファイルを移す。ShowLineNumbersSetting が ViewerStore.init で .standard を直接読む経路もここで AppStores 経由にする。キー定義の形は他の選択肢を潰す判断なので ADR に残す。棚卸しは TASK-945 の Notes。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 設定のキー・既定値・スコープが型付きのキー定義として宣言され、読み書きと未設定の扱いが 1 つの実装を通る
- [x] #2 ストアは UserDefaults ではなく小さなキー値プロトコルに依存し、本番は UserDefaults、テストは辞書実装を渡す
- [x] #3 テストは UserDefaults のサブクラスを使わない(InMemoryUserDefaults を削除)
- [x] #4 ShowLineNumbersSetting が UserDefaults.standard を直接読まない
- [x] #5 キー定義の形を ADR に記録している
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
## 設計

### 1. キー値プロトコル（BefoldKit）

```swift
public protocol KeyValueStorage: AnyObject, Sendable {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
}
extension UserDefaults: KeyValueStorage {}   // 既存メソッドでそのまま満たす
```

- 要求は 3 メソッドだけ。`bool(forKey:)` などの便利メソッドはプロトコルに無いので、ストアから未設定を区別しない読み方は書けない
- テスト用は `DictionaryKeyValueStorage`（BefoldTestSupport、NSLock 付きの辞書、`@unchecked Sendable`）。`makeIsolatedDefaults(prefix:)` は `makeIsolatedStorage()` に改名して辞書実装を返す（81 ファイルは機械的に置換）。`InMemoryUserDefaults` は削除

### 2. 型付きのキー定義（BefoldKit）

```swift
public struct SettingKey<Value: Sendable, Scope: SettingScope>: Sendable {
    public let name: String
    public let defaultValue: Value
    let decode: @Sendable (Any) -> Value?
    let encode: @Sendable (Value) -> Any
}
```

- スコープは幽霊型で表す: `AppWide`（アプリ全体の単一値）/ `WindowDefault`（窓ごとのライブ値の出発点 = ADR 0002 の保存値）/ `PerPath`（ファイル単位）/ `Session`（セッション復元）。945.2 の汎用型は `SettingKey<_, WindowDefault>` だけを受け取るので、スコープは宣言で終わらず型検査に効く
- 作り方は型ごとの静的関数: `.bool` / `.double` / `.string` / `.stringArray` / `.rawRepresentable`（未知の値は既定値）/ `.json`（Codable を Data で）/ `.optional`（nil = キーを消す。CodeFont 用）
- 読み書きは `KeyValueStorage` の拡張 1 か所:
  - `value(_:) -> Value`: 未設定・型違い・decode 失敗はすべて既定値
  - `hasValue(_:) -> Bool`: 未設定の区別が要る呼び手（PathListDefaults の seed、RecentRepositories）用
  - `load(_:) -> SettingLoad<Value>`（`.absent` / `.decoded(Value)` / `.undecodable`）: 壊れた値を上書きしない RecentRepositoriesStore 用
  - `set(_:for:)` / `remove(_:)`
- 未設定の区別は「キーがあるか」で一本化する。`as? Bool ?? true` は `.bool(name, default: true)` で表せる

### 3. 宣言の置き場所

- `enum SettingKeys` を BefoldKit に置き、BefoldKit の型が使うキー（Bookmarks / FindOptions / PathList 系）を宣言
- アプリ側の型（`SidebarLayoutMode` などアプリ target の型）が値になるキーは `SettingKeys+App.swift`（befold target）1 ファイルに `extension SettingKeys` で宣言
- 2 ファイルに分かれるのはモジュール境界のため（BefoldKit からアプリの型が見えない）
- キー名の重複と廃止キーとの衝突は、手で保つ一覧（`allNames`）ではなく検査スクリプトが 2 つの宣言ファイルから名前の文字列を拾って調べる。一覧に足し忘れても検査が空振りしない

### 4. ストアの載せ替え

- 全ストア・補助の `defaults: UserDefaults` を `storage: any KeyValueStorage` に替え、**既定引数 `.standard` を外す**（渡し忘れをコンパイルエラーにする。AppStores の既存方針）。`AppStores` が `UserDefaults.standard` を 1 回だけ渡す
- `ShowLineNumbersSetting` は `AppStores` から storage を受け取る経路へ替え、`ViewerWindowController.init` / `ViewerStore.init` の `defaults: = .standard` を消す（ライブ値＋保存値の形そのものは 945.2）
- `UpdateChannel.read(from:)`、CLI の `BookmarkStore`（suiteName の UserDefaults）も storage を受ける
- `PathListDefaults` / `PathKeyedDictionary` は `SettingKey<[String], _>` / `SettingKey<[String: V], PerPath>` を受ける

### 5. 破れたら落ちるもの

- 検査 `scripts/check-setting-keys.sh`（pre-commit と CI の既存の検査の入口に足す）:
  - 本番コードで UserDefaults 流の読み書き（`object(forKey:` / `removeObject(forKey:` / `bool|string|stringArray|double|integer|dictionary|data|array(forKey:` / `.set(…, forKey:`）を `KeyValueStorage.swift`・`SettingKey*.swift` と許可一覧の外で禁止。`forKey:` 全体は禁止しない（Codable の `decode(_:forKey:)`、KVC の `setValue(_:forKey:)`、辞書の `removeValue(forKey:)` が本番に 20 か所以上あり、誤検知になる。実測）
  - `UserDefaults.standard` は `AppStores` と許可一覧（AppKit の自動保存キーを読む `ViewerSplitViewController`、`UpdateChannel` の呼び手）の外で禁止
  - 2 つの宣言ファイルのキー名に重複が無いこと、`AppStores.retiredDisplayStateKeys` の名前と重ならないこと
  - `--self-test` で各検知が働くことを確かめる（既存の検査スクリプトと同じ作り）
- 未設定の扱いのテスト: Bool 既定 true の未設定 / false 保存、配列の未設定 / 空配列、rawRepresentable の未知値、json の壊れた値（value は既定・load は undecodable）

### 6. 既存の挙動から変わる点

- `.bool` の decode は `as? Bool`（NSNumber を含む）。`bool(forKey:)` は文字列 "YES" / "1" も true に読むが、befold は Bool でしか書かないので実害は無い見込み（未確認: `defaults write -string` で手書きした利用者の値は既定値に戻る）
- テストの型付き読み出し（`bool(forKey:)` など 28 か所、UserDefaults 型を書くテスト 27 ファイル）は、`storage.value(SettingKeys.x)` で宣言済みのキー越しに読む形へ替える

### 7. 対象外（理由つき）

- `ViewerSplitViewController` の `NSSplitView Subview Frames ViewerSplitView` と `HostedPanelWindowController` の `NSWindow Frame <名前>` は AppKit が書くキー。befold の設定ではないので SettingKey にしない。読み取りは `AppKitAutosaveKeys` として許可一覧に載せる（945.2 で開閉の扱いを見直すときに再考）
- 窓ごとのライブ値＋保存値の汎用型（945.2）、CLI の上書き（945.3）、移行表（945.4）、ズームの上限（945.5）

## 型グループの行数

新規ファイル: KeyValueStorage.swift（~80 行）、SettingKey.swift（~120 行）、SettingKeys.swift（~40）、SettingKeys+App.swift（~60）、BefoldTestSupport の DictionaryKeyValueStorage（~40）。既存ストアは行数がほぼ同じか減る（キー名の定数と未設定の分岐が消える）。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装（2026-12-13）:
- 設計どおり KeyValueStorage（3 操作）/ SettingKey<Value, Scope> / SettingKeys（BefoldKit とアプリの 2 ファイル、計 26 キー）を導入。全 17 型が storage を受け取り、.standard の既定引数は撤去。UserDefaults.standard を作るのは AppStores（ほかは許可一覧: AppUpdaterController・BefoldCLICommand の suiteName・ViewerSplitViewController の AppKit autosave）。
- 設計からの変更 1: テスト用の辞書実装は BefoldTestSupport ではなく BefoldKit の InMemoryKeyValueStorage に置いた。BefoldTestSupport は BefoldKit に依存しない決まり（Package.swift の同ターゲットのコメント）があるため。makeIsolatedStorage() は作らず、テストは InMemoryKeyValueStorage() を直に作る。
- 設計からの変更 2: ShowLineNumbersSetting の storage は ViewerWindowDependencies.settingsStorage（AppStores.storage と同じもの）から ViewerStore.init(settingsStorage:) へ渡す。ViewerStore の先頭の必須引数にした。
- 不要になった変換関数 SidebarLayoutMode.stored / SortOrder.stored / CsvNegativeStyle.from を削除（既定の理由はキー宣言の doc へ移した）。pathDictionary は使い手が Double だけなので [String: Double] 専用にした。
- scripts/check-setting-keys.sh（--self-test 付き）を pre-commit と CI に追加。わざと違反を置いて落ちることを確認。check-doc-symbols.sh の self-test が ZoomStore.init(defaults:) を実在例にしていたので init(storage:) に直した。
- 検証: swift test --skip PDF 2055 件 + CLI 83 件 pass、--filter PDF 103 件 pass、xcodegen generate + xcodebuild BUILD SUCCEEDED、swiftlint は origin/main と差分 0（SettingKey の where 句が opening_brace を 1 件出したので制約付き extension へ分けて解消）。
- 修正を戻すと落ちることの実測: hasValue を常に true → SettingKeyTests 2 件、CsvNumberGrouping の既定 false → CsvNumberFormatPreferenceTests 2 件、SidebarLastToggledCollapsed の既定 false → SidebarStateStoreTests 1 件、HeadingJumpLevels の空配列を未設定扱い → HeadingJumpLevelDefaultsTests 1 件が落ちた。
- 文書: ADR 0014（decision-15）、native-app-design.md（モジュールツリーと App/ の表に SettingKeys・AppStores の storage）、testing.md・rules/userdefaults.md・review-swift-tests / gen-swift-test スキルのヘルパー名を更新。
- キー名は変えていないので移行は不要（rules/userdefaults.md の対象外）。挙動の変化は .bool が as? Bool で読む点だけ（ADR に記載）。

責務レビュー（responsibility-reviewer）: Medium 1・Low 3。
- M1 ViewerWindowDependencies.settingsStorage が束の粒度（キーを隠したドメインのストア）と合わない → TASK-945.2 で行番号も汎用型へ移すときに消える足場なので、945.2 の AC #4 として申し送った。
- L1 doc の食い違い（KeyValueStorage / PathListDefaults / PathKeyedDictionary）→ 修正。
- L2 InMemoryKeyValueStorage の本番利用を止めるものが無い → check-setting-keys.sh に (d) を追加し self-test と植えた違反で確認。
- L3 AppStores.init の既定引数 → 撤去し、AppDelegate が UserDefaults.standard を渡す形にした（ADR 0014・decision-15・native-app-design も追随）。
再検証: swift test --skip PDF 2055 + CLI 83 pass、xcodebuild BUILD SUCCEEDED、swiftlint 差分 0。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
設定の読み書きを型付きのキー定義（SettingKey / SettingKeys、26 キー）と 3 操作の KeyValueStorage に通した。全 17 型のストアが storage を必須で受け取り、UserDefaults.standard は AppDelegate が AppStores へ渡す 1 か所だけ。テストは UserDefaults のサブクラスをやめて InMemoryKeyValueStorage を使う。直の読み書き・キー名の重複・廃止キーとの衝突・テスト用実装の本番利用は scripts/check-setting-keys.sh が pre-commit と CI で落とす。ADR 0014 / decision-15 に記録。
<!-- SECTION:FINAL_SUMMARY:END -->
