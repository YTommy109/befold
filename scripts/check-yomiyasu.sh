#!/usr/bin/env bash
set -uo pipefail

# Markdown を yomiyasu の lint に通し、error の候補だけで落とす。
#
# error は「** が太字として描かれない書き方」（bold_not_rendered）で、GitHub でも befold の
# markdown-it でも ** がそのまま表示される。描画の不具合なので機械的に止める。
# warn（比喩動詞・決まり文句など）は意味を見て判断するもので、関門にすると誤検知の除外が
# 本体になる。推敲は yomiyasu スキルで行う（.claude/rules/docs.md）。
#
# yomiyasu は Claude Code のプラグインとして手元に入れるもので、リポジトリには同梱しない。
# 見つからなければ何もせず通す（markdownlint のフックと同じ扱い。CI では回さない）。
#
# 使い方:
#   scripts/check-yomiyasu.sh docs/foo.md ...   # 指定した文書を検査する
#   scripts/check-yomiyasu.sh --self-test       # 検知が働くことを確認する
#
# 終了コード: 0 = error なし（または yomiyasu が無い）、1 = error あり、2 = lint を実行できなかった

# 上書き: YOMIYASU_LINT=/path/to/yomiyasu_lint.py
lint="${YOMIYASU_LINT:-}"
if [ -z "$lint" ]; then
  # バージョン名のフォルダが並ぶので、版の大小で最新を選ぶ（辞書順だと 3.10 が 3.4 より前に来る）
  lint=$(ls -d "$HOME"/.claude/plugins/cache/yomiyasu/yomiyasu/*/skills/yomiyasu/scripts/yomiyasu_lint.py 2> /dev/null | sort -V | tail -1)
fi
if [ -z "$lint" ] || [ ! -f "$lint" ]; then
  echo "yomiyasu 未インストールのためスキップ（/plugin で yomiyasu を入れると検査します）" >&2
  exit 0
fi

check() {
  # ファイル名で渡すと、名前が点で始まるパス（.claude/ や worktree の置き場所）を lint が読まないため、標準入力から渡す
  local out r
  out=$(python3 "$lint" - --fail-on error < "$1" 2>&1)
  r=$?
  case $r in
    0) return 0 ;;
    1)
      echo "$1: yomiyasu の error があります（直し方は各行の「直し方:」に従う）" >&2
      printf '%s\n' "$out" | grep -A1 '\[ERROR\]' >&2
      return 1
      ;;
    *)
      echo "$1: yomiyasu の lint を実行できませんでした（終了コード $r）" >&2
      printf '%s\n' "$out" | tail -5 >&2
      return 2
      ;;
  esac
}

if [ "${1:-}" = "--self-test" ]; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  printf '**`.xml` は種別）**で、表示する。\n' > "$tmp/bad.md"
  printf '**`.xml` は種別）** で、表示する。\n' > "$tmp/good.md"
  check "$tmp/bad.md" 2> /dev/null
  [ $? -eq 1 ] || { echo "self-test 失敗: 描かれない太字を検知できませんでした" >&2; exit 1; }
  check "$tmp/good.md" || { echo "self-test 失敗: 正しい太字を誤検知しました" >&2; exit 1; }
  echo "self-test OK: 描かれない太字を検知し、正しい太字は通過しました"
  exit 0
fi

status=0
for f in "$@"; do
  check "$f"
  r=$?
  [ $r -gt $status ] && status=$r
done
exit $status
