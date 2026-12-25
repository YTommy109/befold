#!/bin/bash
# 紹介動画（TASK-964）を仕上げる: scripts/review-video/edit.sh
#   .tmp/review-video/take.mov（record.sh が撮る）→ .tmp/review-video/review.ja.mp4
# take.mov の前にターミナルの場面を足し、寄りと字幕を付けて書き出す。寄りは 1.0 秒で動かす。
# 窓は 1632x918 に縮めて上に置き、下の帯に字幕を出す（変更箇所に重ねない）
set -euo pipefail
cd "$(dirname "$0")"; OUT=../../.tmp/review-video
r(){ echo "(0.5-0.5*cos(PI*clip((it-$1)/1.0,0,1)))"; }   # 録画の時刻 $1 から 0→1 へ滑らかに動く
S="($(r 1.2)-$(r 6.8))"; M="($(r 10.8)-$(r 16.2))"; T="($(r 18.2)-$(r 22.8))"; J="($(r 28.0)-$(r 40.0))"   # サイドバー / 文書 / 表 / コード
ffmpeg -v error -y -f lavfi -i "color=0x15171c:s=1920x1080:r=30:d=4" -i "$OUT/take.mov" -filter_complex "[0]drawbox=x=260:y=300:w=1400:h=360:color=0x23262e:t=fill,drawbox=x=260:y=300:w=1400:h=56:color=0x323640:t=fill,settb=AVTB[a];[1]fps=30,zoompan=z='1+0.6*$S+0.35*$M+0.8*$T+0.3*$J':x='(iw-iw/zoom)*clip($M+0.65*$T+$J,0,1)':y='(ih-ih/zoom)*clip(0.8*$M+0.1*$J,0,1)':d=1:s=1632x918:fps=30,pad=1920:1080:144:28:color=0x15171c,settb=AVTB[b];[a][b]xfade=transition=fade:duration=0.4:offset=3.6,ass=captions.ja.ass,fade=t=in:d=0.4,fade=t=out:st=47.9:d=0.5,format=yuv420p" -c:v libx264 -crf 18 -preset medium -movflags +faststart "$OUT/review.ja.mp4"
