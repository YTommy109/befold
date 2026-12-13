---
paths:
  - "**/*.swift"
---

# UserDefaults キーの廃止・改名

永続化キーを消す・改名する・意味を変える（値の型や粒度を変える、app-global を
per-file へ移す等）変更では、**キーの読み手を消した時点で移行の可否を確定させる**。
書き手だけを新キーへ差し替えて旧キーを放置すると、ビルドは通り、テストも通り、
既存ユーザーの設定だけが黙って失われる。

キーは `SettingKeys`（`BefoldKit/SettingKeys.swift` と `befold/App/SettingKeys+App.swift`）に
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
- **移行経路は 1 本に畳む。** 既存の一度きり移行があるならそこへ合流させ、
  キーごとに移行関数を増やさない。
- **旧キーは必ず削除する。** 宣言が残るキーは `storage.remove(_:)`、宣言を消したキーは
  `removeObject(forKey:)` で消す。移行がスキップされる経路
  （新キーが既にある等の早期 return）でも消えるよう `defer` に置く。残した stale キーは
  次に同名のキーを再利用したとき誤って読まれる。
- **ユニットテストで担保する。** 最低 3 ケース——(a) 旧値あり → 新形式へ移行される、
  (b) 旧値なし → 既定値のまま何も起きない、(c) 移行済み（新キーあり）→ 移行は
  走らないが stale キーは消える。テストは `InMemoryKeyValueStorage()` の上で
  書く（standard を汚さない）。

参考実装（移行しない側）: `AppStores.removeRetiredDisplayStateKeys` が
「移行先が無いので移行せず、旧キーを一括削除する」形
（`RetiredDisplayStateKeysTests` が旧値あり／旧値なし／一覧の縮みを見る）。
移行する側の前例は表示モードの一度きり移行にあった（合流した移行 + `defer` での
stale キー削除 + 3 ケースのテスト）が、TASK-565 で表示モードの永続化ごと廃止したため
コードには残っていない。読みたい場合は git 履歴の `DisplayModeStore.swift` を参照すること。

根拠（TASK-372 の実測）: 差分表示のユーザー設定を app-global の `SourceDiffEnabled`
から per-file の表示モードへ移す際、per-file の旧 source Bool だけを移行し、
app-global キーの読み手が消えたまま残った。結果、旧状態で「差分 ON + source 表示」
だったファイルが `.diff` として移行されず plain source で開き、stale キーも defaults に
残り続けた。設計段階でこの節のチェックを 1 回通していれば実装前に気づけた型。
