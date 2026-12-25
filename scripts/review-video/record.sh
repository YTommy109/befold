#!/bin/bash
# 紹介動画（TASK-964）の画面を撮る: scripts/review-video/record.sh
#   出力は .tmp/review-video/take.mov。続けて edit.sh で字幕と寄りを付ける。
#
# 必要なもの: /Applications の befold（英語表示）、画面収録と befold を操作する許可（TASK-964 の Notes）。
# 約 1 分かかり、その間は Mac を触らない。通知は集中モードで止めておく。
#
# befold の設定とセッションは書き換えるので、始める前に退避し、終わったら（途中で失敗しても）戻す。
set -euo pipefail
V="$(cd "$(dirname "$0")" && pwd)"; OUT="$(cd "$V/../.." && pwd)/.tmp/review-video"
D=com.degino.befold; BACKUP="$OUT/befold-defaults.plist"; DRIVE="$OUT/drive"
mkdir -p "$OUT"
if [ -e "$BACKUP" ]; then
  echo "前回の退避が残っています（設定が戻っていないおそれ）。確かめて片付けてから、やり直してください:" >&2
  echo "  befold を終了 → defaults import $D '$BACKUP' → rm '$BACKUP'" >&2; exit 1
fi
swiftc -O -o "$DRIVE" "$V/drive.swift"
repo="$(LRU_CACHE_DIR="$V" "$V/../make-git-demo-repo.sh")"

was_running=0
if pgrep -xq befold; then was_running=1; "$DRIVE" quit; fi
defaults export $D "$OUT/exporting.plist"; mv "$OUT/exporting.plist" "$BACKUP"
restore() {
  status=$?; trap - EXIT; set +e; [ -z "${recording:-}" ] || kill "$recording" 2>/dev/null
  if pgrep -xq befold && ! "$DRIVE" quit; then echo "befold を終了できず、設定を戻していません: $BACKUP" >&2; exit 1; fi
  defaults import $D "$BACKUP"; sleep 1; defaults export $D "$OUT/after.plist"
  if cmp -s <(plutil -convert xml1 -o - "$BACKUP") <(plutil -convert xml1 -o - "$OUT/after.plist"); then
    rm "$BACKUP" "$OUT/after.plist"; echo "befold の設定を戻しました"
  else
    echo "設定が元と一致しません。退避を残します: $BACKUP" >&2; status=1
  fi
  [ $was_running = 0 ] || open -a /Applications/befold.app
  exit $status
}
trap restore EXIT; trap 'exit 130' INT TERM

for k in SessionOpenFilePaths SessionLayout SessionActiveFilePath; do defaults delete $D $k 2>/dev/null || true; done
defaults write $D SourceDiffLayout -string inline; defaults write $D ShowChangedFilesOnly -bool false
defaults write $D ShowLineNumbers -bool true; defaults write $D SidebarLayoutMode -string tree
defaults write $D SidebarSortOrder -string folders-first; defaults write $D ShowHiddenFiles -bool false
/Applications/befold.app/Contents/MacOS/befold-cli --sidebar "$repo"
for _ in $(seq 40); do [ -z "$("$DRIVE" windows 2>/dev/null)" ] || break; sleep 0.25; done
sleep 2; "$DRIVE" frame 36 60 1440 810; sleep 2; "$DRIVE" hidecursor; sleep 1

# 時刻は録画開始からの秒。変えたら edit.sh の寄りと captions.ja.ass（録画より 3.6 秒遅い）も合わせる。
rm -f "$OUT/take.mov"; screencapture -x -v -V 45 -R36,60,1440,810 "$OUT/take.mov" & recording=$!
start=$(perl -MTime::HiRes=time -e 'print time')
at() { perl -MTime::HiRes=time,sleep -e '$d=$ARGV[0]+$ARGV[1]-time; sleep $d if $d>0' "$start" "$1"; shift; "$DRIVE" "$@"; }
at 3 press View "Show Changed Files Only"
at 8 row design.md;       at 10 press View "Show Changes"
at 17.5 row benchmarks.csv
at 24 row LRUCache.swift; at 27 press View "Show Diff Side by Side"
at 30 press Edit "Jump…"
for t in 32 34 36 38; do at $t press Edit "Find Next"; done
at 41 press Edit "Jump…"
wait $recording
echo "$OUT/take.mov"
