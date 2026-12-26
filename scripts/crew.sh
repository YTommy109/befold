#!/usr/bin/env bash
# 常駐の担当エージェント（.claude/agents/ の 4 人）を Rex の別タブで起動・終了する。
# 使い方: scripts/crew.sh up <係>... | down [係]... | wait <係>... | status | --self-test
#   up     : 係を befold-<係> の名前で起動する。起動済みなら何もしない。
#            ブランチも未コミットの変更も無い worktree は、先に origin/main へ進める
#   down   : 待機中で、未コミットの変更が無い係を終了する（省略時は全員）。worktree は残す
#   wait   : 挙げた係の誰かが作業を終えるまで待つ。9 分で終わらなければ終了コード 124
#   status : 係の状態と、worktree のブランチ・未コミットの件数を表示する
#   係     : investigator | implementer | reviewer | verifier
# investigator は呼び出し元の作業ツリーで、ほかの 3 人は .cache/worktrees/<係> で動く。
set -euo pipefail

err() { echo "エラー: $*" >&2; exit 1; }

ROLES=(investigator implementer reviewer verifier)

run_self_test() {
  local tmp script
  script="$(cd "$(dirname "$0")" && pwd)/crew.sh"
  tmp="$(cd "$(mktemp -d)" && pwd -P)"
  trap "rm -rf '$tmp'" EXIT
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  mkdir "$tmp/bin"
  git init -q --bare -b main "$tmp/origin.git"
  git clone -q "$tmp/origin.git" "$tmp/main" 2>/dev/null
  (cd "$tmp/main" && git switch -q -c main && git commit -q --allow-empty -m base && git push -q origin main)

  # 偽 claude は sessions.json を返し、偽 rex は起動の引数を記録する
  printf '#!/bin/sh\n[ -e "%s/broken" ] && exit 1\ncat "%s/sessions.json"\n' "$tmp" "$tmp" > "$tmp/bin/claude"
  printf '#!/bin/sh\necho "$*" >> "%s/rex.log"\n' "$tmp" > "$tmp/bin/rex"
  chmod +x "$tmp/bin/claude" "$tmp/bin/rex"

  local fail=0 pid
  report_failure() { echo "self-test 失敗: $*" >&2; fail=1; }
  crew() { (cd "$tmp/main" && PATH="$tmp/bin:$PATH" bash "$script" "$@") >"$tmp/out" 2>&1; }
  session() { printf '[{"name":"befold-implementer","pid":%s,"status":"%s"}]' "$pid" "$1" > "$tmp/sessions.json"; }
  launches() { if [ -e "$tmp/rex.log" ]; then wc -l < "$tmp/rex.log" | tr -d ' '; else echo 0; fi; }

  pid="$(sleep 60 >/dev/null & echo $!)" # 孫にして、終了時のジョブ表示を出さない
  local wt="$tmp/main/.cache/worktrees/implementer"

  # セッションの一覧が取れないときは、居ないとみなして起動しない
  touch "$tmp/broken"
  crew up implementer && report_failure "一覧を取れないのに up が成功しました"
  [ "$(launches)" = 0 ] || report_failure "一覧を取れないのに起動しました"
  rm "$tmp/broken"

  echo '[]' > "$tmp/sessions.json"
  crew up implementer || report_failure "up に失敗しました: $(cat "$tmp/out")"
  grep -qF -- "-c $wt " "$tmp/rex.log" || report_failure "専用の worktree で起動していません"
  [ "$(git -C "$wt" rev-parse --abbrev-ref HEAD)" = HEAD ] || report_failure "worktree が detached ではありません"

  session idle
  crew up implementer || report_failure "起動済みの係への up が失敗しました"
  [ "$(launches)" = 1 ] || report_failure "起動済みの係をもう 1 人起動しました"

  session busy
  CREW_WAIT_INTERVAL=1 CREW_WAIT_TIMEOUT=1 crew wait implementer && report_failure "作業中なのに wait が終わりました"
  session idle
  CREW_WAIT_INTERVAL=0 CREW_WAIT_TIMEOUT=5 crew wait implementer || report_failure "待機中なのに wait が終わりません"

  session busy
  crew down implementer && report_failure "作業中の係への down が成功しました"
  kill -0 "$pid" 2>/dev/null || report_failure "作業中の係を終了しました"

  session idle
  touch "$wt/wip"
  crew down implementer && report_failure "未コミットの変更がある係への down が成功しました"
  kill -0 "$pid" 2>/dev/null || report_failure "未コミットの変更がある係を終了しました"

  rm "$wt/wip"
  crew down implementer || report_failure "down に失敗しました: $(cat "$tmp/out")"
  sleep 1
  kill -0 "$pid" 2>/dev/null && report_failure "待機中の係が終了していません"
  [ -d "$wt" ] || report_failure "down で worktree が消えました"

  # 古い worktree は起動の前に origin/main へ進める。ブランチを開いていれば触らない
  echo '[]' > "$tmp/sessions.json"
  (cd "$tmp/main" && git commit -q --allow-empty -m newer && git push -q origin main)
  crew up implementer || report_failure "古い worktree での up に失敗しました: $(cat "$tmp/out")"
  [ "$(git -C "$wt" log -1 --format=%s)" = newer ] || report_failure "古い worktree が origin/main へ進んでいません"
  git -C "$wt" switch -q -c wip HEAD~1
  crew up implementer || report_failure "ブランチを開いた worktree での up に失敗しました"
  [ "$(git -C "$wt" branch --show-current)" = wip ] || report_failure "開いていたブランチから切り替えました"
  local launched; launched="$(launches)"

  # worktree を作れなければ起動しない
  mv "$tmp/origin.git" "$tmp/origin.moved"
  crew up reviewer && report_failure "worktree を作れないのに up が成功しました"
  [ "$(launches)" = "$launched" ] || report_failure "worktree を作れないのに起動しました"

  crew up nobody && report_failure "存在しない係を受け付けました"

  [ "$fail" -eq 0 ] && echo "self-test OK: 二重に起動せず、作業中と未コミットの係は終了しない"
  return "$fail"
}

cmd="${1:-}"
[ $# -gt 0 ] && shift
case "$cmd" in
  --self-test) run_self_test; exit ;;
  up|wait) [ $# -gt 0 ] || err "係を指定してください（${ROLES[*]}）" ;;
  down|status) [ $# -gt 0 ] || set -- "${ROLES[@]}" ;;
  *) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; [ "$cmd" = -h ] || [ "$cmd" = --help ]; exit ;;
esac
for role in "$@"; do
  case " ${ROLES[*]} " in *" $role "*) ;; *) err "不明な係: '$role'（${ROLES[*]}）" ;; esac
done

HERE="$(git rev-parse --show-toplevel)"
MAIN_WT="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
SESSIONS="$(claude agents --json)" || err "Claude のセッション一覧を取得できません"

dir_of() { if [ "$1" = investigator ]; then echo "$HERE"; else echo "$MAIN_WT/.cache/worktrees/$1"; fi; }
# 「pid 状態」を返す。居なければ空
session_of() { jq -r --arg n "befold-$1" '.[] | select(.name == $n) | "\(.pid) \(.status)"' <<< "$SESSIONS"; }
dirty_count() { git -C "$1" status --porcelain | wc -l | tr -d ' '; }

up() {
  local role="$1" dir; dir="$(dir_of "$role")"
  if [ -n "$(session_of "$role")" ]; then echo "$role: 起動済み"; return; fi
  if [ ! -d "$dir" ]; then
    # 呼び出し元が || で受けるため set -e が効かない。失敗はここで返す
    git fetch --quiet origin main || return 1
    git worktree add --detach "$dir" origin/main || return 1
  elif [ "$role" != investigator ] && [ -z "$(git -C "$dir" branch --show-current)" ] && [ "$(dirty_count "$dir")" -eq 0 ]; then
    # 古いままだと、係の定義（.claude/agents/）も古いか、まだ無い
    git fetch --quiet origin main || return 1
    git -C "$dir" switch --quiet --detach origin/main || return 1
  fi
  rex window new "befold-$role" -c "$dir" --focus=false --json -- \
    claude --agent "$role" -n "befold-$role" >/dev/null || return 1
  echo "$role: 起動しました（${dir}）"
}

down() {
  local role="$1" dir pid state; dir="$(dir_of "$role")"
  read -r pid state <<< "$(session_of "$role")"
  if [ -z "$pid" ]; then echo "$role: 起動していません"; return; fi
  if [ "$state" != idle ]; then echo "$role: 終了しません（状態: $state）" >&2; return 1; fi
  # investigator は指揮者の作業ツリーを読むだけなので、変更があっても本人のものではない
  if [ "$role" != investigator ] && [ "$(dirty_count "$dir")" -gt 0 ]; then
    echo "$role: 終了しません（未コミットの変更あり: $dir）" >&2; return 1
  fi
  kill "$pid"
  echo "$role: 終了しました"
}

status() {
  local role="$1" dir state; dir="$(dir_of "$role")"
  state="$(session_of "$role")"; state="${state#* }"
  if [ -d "$dir" ]; then
    echo "$role: ${state:-停止}  $(git -C "$dir" log -1 --format='%h' HEAD) $(git -C "$dir" branch --show-current)  未コミット $(dirty_count "$dir") 件  $dir"
  else
    echo "$role: ${state:-停止}  worktree なし"
  fi
}

# 依頼を送った直後の係はまだ idle に見えるので、先に 1 回分待ってから状態を見る
wait_any() {
  local deadline=$((SECONDS + ${CREW_WAIT_TIMEOUT:-540})) role state
  while [ "$SECONDS" -lt "$deadline" ]; do
    sleep "${CREW_WAIT_INTERVAL:-15}"
    SESSIONS="$(claude agents --json)" || err "Claude のセッション一覧を取得できません"
    for role in "$@"; do
      state="$(session_of "$role")"; state="${state#* }"
      if [ "$state" != busy ]; then echo "$role: ${state:-停止}"; return; fi
    done
  done
  echo "時間切れ: まだ作業中です（$*）" >&2; return 124
}

if [ "$cmd" = wait ]; then wait_any "$@"; exit; fi

result=0
for role in "$@"; do "$cmd" "$role" || result=1; done
exit "$result"
