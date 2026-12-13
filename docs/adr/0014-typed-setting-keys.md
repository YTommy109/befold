# ADR 0014: 設定は型付きのキー定義と 3 操作のキー値プロトコルを通して読み書きする

- ステータス: Accepted
- 日付: 2026-12-13
- backlog decision: decision-15
- 関連: TASK-945（親）、TASK-945.1（この決定の実装）、ADR 0002（窓の状態）

<!-- constrained-by ./0002-presentation-state-and-capabilities.md -->
<!-- constrained-by ../dev/native-app-design.md -->

## Context

### 現状（実測 / 2026-12-13 時点、TASK-945.1 の着手前）

UserDefaults を読み書きする型は 17 あり、どれも `defaults.bool(forKey: "X")` の形で
キー名の文字列リテラルを直に持っていた。「未設定」の扱いは型ごとに違い、少なくとも
6 通りあった。

- `bool(forKey:)` をそのまま読む（未設定と false が区別できない）
- `object(forKey:) as? Bool ?? true` で既定のオンを作る
- `object(forKey:) != nil` を先に見てから `bool(forKey:)` を読む
- `stringArray(forKey:)` の nil を既定へ、空配列はそのまま尊重する
- 列挙は型ごとの変換関数（`SidebarLayoutMode.stored(_:)`・`CsvNegativeStyle.from(rawValue:)` など）
- JSON は `data(forKey:)` を読み、デコードできなければ空扱い、または壊れた値として温存する

ストアの多くは `init(defaults: UserDefaults = .standard)` の既定引数を持っていた。
渡し忘れても、コンパイルエラーにならずに本番の設定へ書く。テストは UserDefaults の
サブクラス（`InMemoryUserDefaults`）を作り、実装が経由しうる型付きセッターを個別に塞いでいた。

## Decision

1. ストアは `KeyValueStorage` に依存する。要求は `object(forKey:)` / `set(_:forKey:)` /
   `removeObject(forKey:)` の 3 つだけで、`UserDefaults` はそのまま準拠する。便利メソッドを
   要求に含めないので、未設定と false を区別しない読み方をストアから書けない。
2. 設定は `SettingKey<Value, Scope>` として宣言する。宣言はキー名・既定値・保存形式との
   変換を持つ。`Scope` は範囲を表す型引数（`AppWide` / `WindowDefault` / `PerPath` /
   `Session`）で、値は持たない。
3. 読み書きは `storage.value(_:)` / `storage.set(_:for:)` に限る。未設定・型違い・知らない
   列挙値は、どれも宣言した既定値として読む。壊れた値を既定値と区別したい呼び手だけが
   `storage.load(_:)` で `.undecodable` を受け取る。
4. 宣言の置き場は 2 ファイルに限る（BefoldKit の `SettingKeys.swift` と、アプリ側の型を
   値に持つ設定のための `SettingKeys+App.swift`）。
5. ストアと `AppStores` の init に `.standard` の既定引数を置かない。本番は `AppDelegate` が
   `UserDefaults.standard` を `AppStores` へ渡し、`AppStores` が全ストアへ配る。テストは
   `InMemoryKeyValueStorage` を渡す。
6. 1・3・5 と、キー名の重複・廃止キーとの衝突・本番コードでの `InMemoryKeyValueStorage` の使用を `scripts/check-setting-keys.sh` が
   pre-commit と CI で落とす。

## Consequences

- 「未設定」の扱いが宣言 1 か所で決まる。ストアごとの変換関数（`SidebarLayoutMode.stored(_:)`
  など）は不要になったので消した。
- 範囲が型に載る。窓ごとのライブ値と保存値をまとめる汎用型（TASK-945.2）は
  `WindowDefault` のキーだけを受け取れる。
- 挙動の変化が 1 つある。`.bool` は `as? Bool` で読むので、`defaults write` で文字列の
  `"YES"` を書いた値は既定値に戻る（`bool(forKey:)` は真として読んでいた）。アプリ自身は
  文字列を書かないので、影響は手で書き換えた設定に限られる。
- AppKit が自分で書く autosave のキー（分割ビューの寸法・パネル窓の位置）は対象外とする。
  AppKit が書いて AppKit が読む値で、befold の設定ではない。

## Alternatives

- キー名を文字列定数の列挙にするだけにする: キー名の散らばりは直るが、既定値と
  「未設定」の扱いが呼び手ごとに残る。6 通りの不揃いはそこから生まれていた。
- `@AppStorage` / プロパティラッパーを使う: SwiftUI の外にあるストアや、窓ごとの
  ライブ値と保存値を分ける形（ADR 0002）に合わない。置き場の差し替えも
  `UserDefaults` のインスタンス単位になり、テストは UserDefaults を作ることになる。
- テスト用の UserDefaults サブクラスを残す: ストアが UserDefaults に依存する限り、
  型付きセッターのような口が増えるたびに塞ぐ必要がある。依存先を 3 操作に絞るほうが
  塞ぐ口そのものが無くなる。
