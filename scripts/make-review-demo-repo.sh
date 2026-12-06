#!/usr/bin/env bash
# scripts/make-review-demo-repo.sh
#
# 記事「AI が書いた変更を読む」（site/content/ai-code-review.*.md）のスクリーンショット用に、
# 記事を書いた当時（#584 の作業中）のブランチ状態を使い捨てのリポジトリに組み立てる。
#
# 記事本文は「views フォルダの 11 ファイルが、変更のある 4 ファイルに絞られる」と書いている。
# 634c7cd4^ の site/src/views は 8 ファイルで、そこへ記事用の 3 ファイルを追加（A）し、
# shell.tsx を変更（M）した状態がそれにあたる。差分表示の題材は同じブランチで変更した
# 医療費テンプレートの README.md。
#
# befold 自身の作業ツリーを汚さないよう、git オブジェクトから archive で取り出して作る。
#
# 使い方: scripts/make-review-demo-repo.sh [出力先]
#   出力先の既定は "${TMPDIR:-/tmp}/befold-review-demo/befold"。毎回消して作り直す。
#   生成したパスを標準出力へ 1 行で返す。
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
base=634c7cd4^
head=634c7cd4
changed=(
    site/src/views/article-medical-expenses.tsx
    site/src/views/article.tsx
    site/src/views/usecases.tsx
    site/src/views/shell.tsx
    site/public/templates/medical-expenses/README.md
)

target="${1:-${TMPDIR:-/tmp}/befold-review-demo/befold}"
rm -rf "$target"
mkdir -p "$target"

git -C "$repo_root" archive "$base" site/src/views site/public/templates/medical-expenses | tar -x -C "$target"

cd "$target"
git init -q -b main
git config user.email "demo@example.com"
git config user.name "befold demo"
git add -A
git commit -qm "Base"

git checkout -q -b feature/usecase-articles
git -C "$repo_root" archive "$head" "${changed[@]}" | tar -x -C "$target"
git add -A
git commit -qm "Add article pages"

echo "$target"
