---
name: review-swift-tests
description: Swift テストコードを docs/dev/rules/testing.md と comments.md の規約に基づいてレビューする
---

## Review Swift Tests

Swift テストコードを規約に照らしてレビューする。基準は規約文書だけに置き、
このスキルには写さない（写しは規約の改定に追随せず古くなる）。

### 使い方

引数としてファイルパスまたはディレクトリパスを受け取る。引数がなければ
`git diff --name-only origin/main...HEAD` と `git diff --name-only HEAD` に出る `.swift` のうち、
テストターゲット（`BefoldApp/*Tests/`）と `BefoldTestSupport/` のものを対象にする。

### Steps

1. `docs/dev/rules/testing.md` と `docs/dev/rules/comments.md` を全文読む。
2. 対象ファイルと、対応するプロダクトコードを読む。
3. 規約の節ごとに違反がないかを確かめる。「テストの網羅」の節は、プロダクトコードと突き合わせて判断する。
4. 指摘はコードを読み直して確かめてから、ファイルごとに報告する。

### 出力フォーマット

```markdown
## <ファイルパス>

- **<規約の節>**（重大 / 軽微）: <具体的な指摘と直し方> (L<行番号>)
- **不足しているケース**: <足りないテストと、それが守る振る舞い>
```

最後に、対象のファイル数と指摘の件数を書く。指摘がなければ「指摘なし」と書き、見た範囲を添える。

引数: $ARGUMENTS
