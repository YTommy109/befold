#!/usr/bin/env bash
set -euo pipefail

# optional の存在型が `(any P)?` と括弧付きで書かれていることを確認する。
#
# なぜ機械で止めるか:
# 手元の Swift(6.4.2)は `any P?` を通すが、CI の Xcode 26.6 は
# `optional 'any' type must be written '(any P)?'` で落とす(TASK-945.1 で CI が 1 回落ちた)。
# 手元のビルドとテストでは気づけないため、コミットの時点で止める。CI は自分のコンパイラで
# 落とすので、このスクリプトは pre-commit でだけ回す。
#
# grep で検索する(rg は GitHub Actions の ubuntu ランナーに入っていない)。

ROOT="$(git rev-parse --show-toplevel)"
PATTERN='(^|[^(A-Za-z0-9_])any[[:space:]]+[A-Za-z_][A-Za-z0-9_.]*(<[^>]*>)?\?'

find_violations() {
  grep -rnE --include='*.swift' --exclude-dir='.build' "$PATTERN" "$@" 2>/dev/null \
    | grep -vE ':[0-9]+:[[:space:]]*//' || true
}

if [[ "${1:-}" == "--self-test" ]]; then
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  fail() { echo "self-test 失敗: $1" >&2; exit 1; }
  for line in 'let s: any KeyValueStorage? = nil' 'var r: any WindowDefaultRecording<Bool>?' \
    'func f(_ x: any Foo.Bar?) {}'; do
    printf '%s\n' "$line" > "$tmp/A.swift"
    [[ -n "$(find_violations "$tmp")" ]] || fail "'$line' を検知できていない"
  done
  for line in 'let s: (any KeyValueStorage)? = nil' 'var r: (any WindowDefaultRecording<Bool>)?' \
    '// any Foo? はコメントなので許可' 'let company: Company? = nil' 'let x: any Foo = y'; do
    printf '%s\n' "$line" > "$tmp/A.swift"
    [[ -z "$(find_violations "$tmp")" ]] || fail "'$line' で鳴っている"
  done
  echo "self-test: OK"
  exit 0
fi

violations="$(find_violations "$ROOT/BefoldApp")"
if [[ -n "$violations" ]]; then
  echo "optional の存在型は '(any P)?' と書く(CI の Xcode 26.6 は 'any P?' を拒否する):" >&2
  printf '%s\n' "$violations" >&2
  exit 1
fi
