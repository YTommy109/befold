#!/usr/bin/env bash
set -euo pipefail

# 解析用 D1 の読み取り専用ガード（scripts/analytics-query.sh）が実効であることを
# コミット時点で確認する。ガードの判定を緩めると、拒否すべき SQL を通した時点で
# self-test が落ちる。
#
# 旧形式の pre-commit フック（scripts を 1 本ずつ並べたもの）が引数を渡せないので、
# --self-test を固定で呼ぶだけの薄いラッパにしてある。新しい形式（scripts/pre-commit.sh →
# scripts/checks.sh）は analytics-query.sh --self-test を直接呼ぶので、これを使わない。
# 各クローンで scripts/setup-git-hooks.sh を実行し直したら削除する（TASK-948.4）。

ROOT="$(git rev-parse --show-toplevel)"
exec "$ROOT/scripts/analytics-query.sh" --self-test
