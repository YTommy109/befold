#!/usr/bin/env bash
# befold の設定とセッションを退避し、元へ戻す。撮影や実機確認で設定を書き換える前後に使う。
# 使い方: scripts/befold-defaults.sh save|restore <退避先の plist> | --self-test
#   save    : 退避する。退避先がすでにあれば、前回の設定が戻っていないおそれがあるので止まる
#   restore : 戻して、元と一致することを確かめてから退避を消す。一致しなければ退避を残す
# befold は終了時にセッションを書くので、どちらも befold を終了してから実行する。
set -euo pipefail

err() { echo "エラー: $*" >&2; exit 1; }

DOMAIN="${BEFOLD_DEFAULTS_DOMAIN:-com.degino.befold}"

run_self_test() {
  local script tmp fail=0
  # CI の checks は Linux で動き、defaults が無い。手元の pre-commit では必ず回る
  command -v defaults >/dev/null || { echo "self-test 省略: macOS 専用です"; return 0; }
  script="$(cd "$(dirname "$0")" && pwd)/befold-defaults.sh"
  tmp="$(mktemp -d)"
  export BEFOLD_DEFAULTS_DOMAIN="com.degino.befold-self-test.$$" # 本物の設定に触れない
  trap "defaults delete $BEFOLD_DEFAULTS_DOMAIN 2>/dev/null || true; rm -rf '$tmp' '$HOME/Library/Preferences/$BEFOLD_DEFAULTS_DOMAIN.plist'" EXIT
  mkdir "$tmp/bin"; printf '#!/bin/sh\n[ -e "%s/running" ]\n' "$tmp" > "$tmp/bin/pgrep"; chmod +x "$tmp/bin/pgrep"
  report_failure() { echo "self-test 失敗: $*" >&2; fail=1; }
  tool() { PATH="$tmp/bin:$PATH" bash "$script" "$1" "$tmp/saved.plist" >"$tmp/out" 2>&1; }
  value() { defaults read "$BEFOLD_DEFAULTS_DOMAIN" "$1" 2>/dev/null || true; }

  defaults write "$BEFOLD_DEFAULTS_DOMAIN" Kept -string before
  touch "$tmp/running"
  tool save && report_failure "befold の動作中に退避しました"
  rm "$tmp/running"
  tool save || report_failure "退避に失敗しました: $(cat "$tmp/out")"
  tool save && report_failure "前回の退避を上書きしました"

  defaults write "$BEFOLD_DEFAULTS_DOMAIN" Kept -string after
  defaults write "$BEFOLD_DEFAULTS_DOMAIN" Added -string new
  touch "$tmp/running"
  tool restore && report_failure "befold の動作中に戻しました"
  rm "$tmp/running"
  tool restore || report_failure "復元に失敗しました: $(cat "$tmp/out")"
  [ "$(value Kept)" = before ] || report_failure "変えた値が戻っていません"
  [ -z "$(value Added)" ] || report_failure "足した値が残っています"
  [ ! -e "$tmp/saved.plist" ] || report_failure "復元の後に退避が残っています"
  tool restore && report_failure "退避が無いのに復元が成功しました"

  [ "$fail" -eq 0 ] && echo "self-test OK: 退避は上書きせず、元と一致したときだけ復元を終える"
  return "$fail"
}

cmd="${1:-}"
case "$cmd" in
  --self-test) run_self_test; exit ;;
  save|restore) [ $# -eq 2 ] || err "退避先の plist を 1 つ指定してください" ;;
  *) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; [ "$cmd" = -h ] || [ "$cmd" = --help ]; exit ;;
esac
file="$2"
if pgrep -xq befold; then err "befold が動作中です。終了してからやり直してください"; fi

if [ "$cmd" = save ]; then
  [ ! -e "$file" ] || err "前回の退避が残っています（設定が戻っていないおそれ）。確かめてから restore してください: $file"
  mkdir -p "$(dirname "$file")"
  # 途中で止まった書きかけを、完成した退避と取り違えないよう、確かめてから置く
  defaults export "$DOMAIN" "$file.partial"
  plutil -lint -s "$file.partial"
  mv "$file.partial" "$file"
  echo "befold の設定を退避しました: $file"
else
  [ -f "$file" ] || err "退避がありません: $file"
  plutil -lint -s "$file"
  # import は後から足されたキーを消さないので、先に空にする
  defaults delete "$DOMAIN" 2>/dev/null || true
  defaults import "$DOMAIN" "$file"
  sleep 1
  xml() { plutil -convert xml1 -o - "$1"; }
  defaults export "$DOMAIN" "$file.after"
  cmp -s <(xml "$file") <(xml "$file.after") || err "設定が元と一致しません。退避を残します: ${file}（今の設定: ${file}.after）"
  rm "$file" "$file.after"
  echo "befold の設定を戻しました"
fi
