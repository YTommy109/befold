# /check — 品質チェック

以下を順番に実行して結果を報告してください。

1. **ビルド**

   ```bash
   (cd BefoldApp && swift build)
   ```

2. **Swift テスト**

   テストターゲットごとに別プロセスで回す（CI と同じ。理由は `.claude/CLAUDE.md` のテスト規約）。

   ```bash
   for t in befoldTests befoldWebKitTests befoldPDFTests befoldCLITests; do
     (cd BefoldApp && swift test --filter "^$t\\.") || echo "失敗: $t"
   done
   ```

3. **JS テスト・lint・バンドル整合**（viewer-src/ / viewer.html 用）

   ```bash
   (cd BefoldApp && { [ -d node_modules ] || npm ci; })
   (cd BefoldApp && npx jest)
   (cd BefoldApp && npm run lint)
   (cd BefoldApp && npm run typecheck:viewer)
   (cd BefoldApp && npm run check:viewer-bundle)
   ```

   `node_modules` が無い環境では先に `npm ci` が必要（`npx jest` の都度取得を避ける）。
   `check:viewer-bundle` で差分が出たら `npm run build:viewer` の結果をコミットする。

問題が見つかった場合は修正してから再実行してください。すべて通過したら「✅ チェック完了」と報告してください。
