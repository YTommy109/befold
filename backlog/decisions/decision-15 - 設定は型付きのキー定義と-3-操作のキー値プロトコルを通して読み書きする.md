---
updated_date: '2026-12-13T04:34:11Z'
id: decision-15
title: 設定は型付きのキー定義と 3 操作のキー値プロトコルを通して読み書きする
date: '2026-12-13T04:26:38Z'
status: accepted
---
## Context

<!-- SECTION:CONTEXT:BEGIN -->
本文は ADR に置く（docs/adr/0014-typed-setting-keys.md）。
<!-- SECTION:CONTEXT:END -->

## Decision

<!-- SECTION:DECISION:BEGIN -->
ストアは KeyValueStorage（object/set/removeObject の 3 操作）に依存し、設定は SettingKey<Value, Scope> として SettingKeys の 2 ファイルに宣言する。読み書きは storage.value(_:) / storage.set(_:for:) に限り、未設定・型違い・知らない値は宣言した既定値として読む。本番は AppDelegate が UserDefaults.standard を AppStores へ渡し、AppStores が全ストアへ配る（既定引数は置かない）。scripts/check-setting-keys.sh が直の読み書き・キー名の重複・廃止キーとの衝突・本番コードでの InMemoryKeyValueStorage を落とす。
<!-- SECTION:DECISION:END -->

## Consequences

<!-- SECTION:CONSEQUENCES:BEGIN -->
未設定の扱いが宣言 1 か所で決まる。範囲が型に載り、TASK-945.2 の汎用型は WindowDefault のキーだけを受け取れる。defaults write で文字列の YES を書いた Bool は既定値に戻る。
<!-- SECTION:CONSEQUENCES:END -->

## Alternatives

<!-- SECTION:ALTERNATIVES:BEGIN -->
キー名の定数化だけ / @AppStorage / テスト用 UserDefaults サブクラスの維持（ADR に理由）
<!-- SECTION:ALTERNATIVES:END -->

