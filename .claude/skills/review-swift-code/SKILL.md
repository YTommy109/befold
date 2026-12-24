---
name: review-swift-code
description: Swift プロダクトコードを docs/dev/rules/product-code.md と comments.md の規約に基づいてレビューする
---

## Review Swift Code

Swift プロダクトコードを規約に照らしてレビューする。基準は規約文書だけに置き、
このスキルには写さない（写しは規約の改定に追随せず古くなる）。

### 使い方

引数としてファイルパスまたはディレクトリパスを受け取る。引数がなければ
`git diff --name-only origin/main...HEAD` と `git diff --name-only HEAD` に出る `.swift` を対象にする。
テストターゲット（`BefoldApp/*Tests/` と `BefoldTestSupport/`）は除き、`review-swift-tests` スキルで扱う。

### Steps

1. `docs/dev/rules/product-code.md` と `docs/dev/rules/comments.md` を全文読む。
2. 対象ファイルを読み、規約の節ごとに違反がないかを確かめる。行数・複雑度・行長は
   SwiftLint と `scripts/check-type-group-size.sh` が検査するので、目視では数えない。
3. 指摘はコードを読み直して確かめてから、ファイルごとに報告する。

### 出力フォーマット

```markdown
## <ファイルパス>

- **<規約の節>**（重大 / 軽微）: <具体的な指摘と直し方> (L<行番号>)
```

最後に、対象のファイル数と指摘の件数を書く。指摘がなければ「指摘なし」と書き、見た範囲を添える。

引数: $ARGUMENTS
