#!/usr/bin/env bash
set -euo pipefail

# pre-commit の中身（TASK-948.4）。フックはこのファイルを呼ぶだけなので、検査を足し引きしても
# scripts/setup-git-hooks.sh を実行し直さなくてよい。
#
# - block-main-commits.sh: main への直接コミットを、他の検査より先に弾く
# - swiftformat-lint.sh / oxc-lint.sh: CI のビルドのジョブ・js-test と同じ整形と lint
# - checks.sh: CI（checks.yml）と同じ、ソースを読むだけの検査一式
# - warn-type-group-growth.sh: 型グループの肥大化の警告。これだけは終了コードで落とさない。
#   作業の途中段階でコミットが止まると --no-verify を常用する圧力になり、フック全体が
#   形骸化するため。ブロックは CI（checks.yml の check-type-group-size.sh --check）で行う。

ROOT="$(git rev-parse --show-toplevel)"
"$ROOT/scripts/block-main-commits.sh"
"$ROOT/scripts/swiftformat-lint.sh"
"$ROOT/scripts/oxc-lint.sh"
"$ROOT/scripts/checks.sh"
"$ROOT/scripts/warn-type-group-growth.sh"
