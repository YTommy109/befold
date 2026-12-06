#!/usr/bin/env bash
# scripts/make-ogp-demo-docs.sh
#
# OGP 画像の素材（site/tools/ogp-screenshot.png）の被写体を作る。
# 「Markdown に Mermaid を埋め込んだ、よくある設計メモ」をサイドバー付きで見せる絵なので、
# docs/ に設計文書が並び、architecture.md に図と表がある状態を組み立てる。
# 撮影は scripts/capture-screenshots.applescript の ogp-screenshot が行う。
#
# 使い方: scripts/make-ogp-demo-docs.sh [出力先]
#   出力先の既定は "${TMPDIR:-/tmp}/befold-ogp-demo/docs"。毎回消して作り直す。
#   生成したパスを標準出力へ 1 行で返す。
set -euo pipefail

target="${1:-${TMPDIR:-/tmp}/befold-ogp-demo/docs}"
rm -rf "$target"
mkdir -p "$target"
cd "$target"

for name in adr-001-storage api-reference changelog contributing data-model deployment \
    onboarding release-checklist testing-strategy; do
    printf '# %s\n' "$name" > "$name.md"
done

cat > architecture.md <<'EOF'
# 読み込みパイプライン

ファイルの変更を検知してから画面に出るまでを、同一プロセス内の一方向の流れにまとめる。

```mermaid
flowchart LR
    watcher[FileWatcher] --> store[ViewerStore] --> split{分割できる形式?}
    split -- はい --> chunk[先頭チャンク] --> web[WKWebView]
    split -- いいえ --> whole[全文] --> web
```

## 分割の方針

| 形式 | 切る単位 | 上限 |
| --- | --- | ---: |
| Markdown | 空行境界 | 100MB |
| CSV / TSV | 行境界 | 100MB |
| Mermaid / SVG | 分割不可 | 10MB |

表やコードフェンスの内側では切らない。Mermaid は図の定義全体が揃っていないと描画できないため、分割の対象から外す。
EOF

echo "$target"
