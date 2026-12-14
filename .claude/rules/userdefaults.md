---
paths:
  - "**/*.swift"
---

# UserDefaults キーの廃止・改名

永続化キーを消す・改名する・意味を変える（値の型や粒度を変える、app-global を
per-file へ移す等）変更では、**キーの読み手を消した時点で移行の可否を確定させる**。
書き手だけを新キーへ差し替えて旧キーを放置すると、ビルドは通り、テストも通り、
既存ユーザーの設定だけが黙って失われる。

キーは `SettingKeys`（`BefoldCore/SettingKeys.swift` と `befold/App/SettingKeys+App.swift`）に
宣言し、ストアは `storage.value(_:)` / `storage.set(_:for:)` で読み書きする（TASK-945.1）。
キー名の重複と廃止キーとの衝突は `scripts/check-setting-keys.sh` が落とす。

変更のたびに次を満たす。

- **旧キーの読み手をすべて洗う。** 新キーを足したら `rg '"<旧キー名>"'` で旧キー
  リテラルの出現箇所を数え、読み手が 0 になっていないかを確認する。0 になったキーは
  「移行する」か「移行しない」のどちらかを**明示的に決める**（決めた結果を
  タスクの Implementation Notes に残す）。判断を保留したまま次へ進まない。
- **移行するなら、旧値の意味を保って新形式へ写す。** 旧キーが複数ある場合は
  組み合わせを潰さない（例: app-global の「差分 ON」と per-file の「source 表示」の
  積が `.diff` にあたる、という関係を落とさない）。
- **移行経路は 1 本に畳む。** 移行は `SettingsMigration`（`BefoldCore/SettingsMigration.swift`）の
  表に段を**末尾へ**足す（TASK-945.4）。段は版数で 1 度だけ走る。ストアの `init` や起動処理に
  個別の移行を書かない。
- **旧キーは必ず削除する。** 宣言が残るキーは `storage.remove(_:)`、宣言を消したキーは
  `removeObject(forKey:)` で消す。移行がスキップされる経路
  （新キーが既にある等の早期 return）でも消えるよう `defer` に置く。残した stale キーは
  次に同名のキーを再利用したとき誤って読まれる。廃止キーを既存の段の一覧へ足しても、その段を済ませた
  利用者には届かない。廃止するキーは新しい段を末尾に足して消し、その一覧は `retired…Keys` という
  名前の配列に置く（`scripts/check-setting-keys.sh` がこの名前の配列をすべて拾う）。
- **ユニットテストで担保する。** 最低 3 ケース——(a) 旧値あり → 新形式へ移行される、
  (b) 旧値なし → 既定値のまま何も起きない、(c) 移行済み（新キーあり）→ 移行は
  走らないが stale キーは消える。テストは `InMemoryKeyValueStorage()` の上で
  書く（standard を汚さない）。

参考実装: 移行しない側は `SettingsMigration` の版 1（`removeRetiredDisplayStateKeys`）で、
移行先が無いので旧キーを一括削除する。`RetiredDisplayStateKeysTests` が旧値あり／旧値なし／
一覧の縮みを見る。移行する側は版 2（`migrateBookmarks`）で、旧キーを `defer` で削除し、
`BookmarkStoreMigrationTests` が 3 ケースを見る。段が版数どおりに走ることは `SettingsMigrationTests` が見る。

根拠（TASK-372 の実測）: 差分表示のユーザー設定を app-global の `SourceDiffEnabled`
から per-file の表示モードへ移す際、per-file の旧 source Bool だけを移行し、
app-global キーの読み手が消えたまま残った。結果、旧状態で「差分 ON + source 表示」
だったファイルが `.diff` として移行されず plain source で開き、stale キーも defaults に
残り続けた。設計段階でこの節のチェックを 1 回通していれば実装前に気づけた型。
