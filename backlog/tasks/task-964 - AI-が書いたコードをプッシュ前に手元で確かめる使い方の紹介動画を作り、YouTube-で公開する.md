---
id: TASK-964
title: AI が書いたコードをプッシュ前に手元で確かめる使い方の紹介動画を作り、YouTube で公開する
status: To Do
assignee: []
created_date: '2026-12-24T14:25:18Z'
updated_date: '2026-12-25T15:31:18Z'
field_updated_at:
  content: '2026-12-25T15:31:18.083Z'
labels:
  - marketing
  - site
milestone: m-10
dependencies:
  - TASK-968
references:
  - scripts/make-git-demo-repo.sh
  - scripts/make-review-demo-repo.sh
  - site/public/demo-video.js
  - site/src/lib/referrer.ts
  - scripts/review-video/record.sh
priority: medium
type: task
ordinal: 912000
workflow_history:
  - at: '2026-12-24T14:25:20Z'
    status: To Do
  - at: '2026-12-25T15:31:18Z'
    checked: {ac: [3]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
機能説明の文書だけではアピールが弱いので、使い方を見せる動画を作る（2026-12-24 のユーザーの提案。冬休みに MacBook Pro で続ける）。伝えたいことは 3 つある。
- Markdown / Mermaid だけでなく、多くの種類のファイルを見られる
- git の差分表示が充実していて、プルリクのレビューが快適になる
- TSV などのデータビューアとしても使い道が多い

機能ごとではなく、困りごとごとに 1 本作る案（Claude の提案。ユーザーは未確認）:
1. AI が書いたコードを、GitHub へプッシュする前に手元で確かめる（約 50 秒。2026-12-26 に試作で決めた）: `befold .` で開く、変更ファイルだけに絞ったサイドバー、Markdown と CSV をレンダリングしたまま見る差分、変わった語の強調、左右の表示、離れた変更箇所へのジャンプ
2. AI が書いた文書をその場で読む（1 分）: 保存するたびに図と文書が描き直される
3. CSV / TSV を開いて、変わった行を見つける（1〜2 分）: 表での表示、検索、レコード単位の差分
4. 何でも同じ窓で開く（1 分）: Mermaid、PDF、画像、HTML、ソースコードの切り替え、Finder のスペースキー

このタスクで作るのは 1 だけ。2〜4 は、1 の反応を見てから別に起票する。

1 で守ること: befold は変更を読むためのもので、直すのはエディターや AI、プッシュは git で行う。befold の中で直したりプッシュしたりできるように見せない。

作り方の案:
- 画面の操作と短い字幕を主にし、日本語版と英語版を同じ映像から作る
- デモ用の git リポジトリは scripts/make-git-demo-repo.sh と scripts/make-review-demo-repo.sh で作れる。実際の仕事のコードは映さない
- 分担の案: 台本・素材・字幕・サイトへの掲載は Claude、撮影と YouTube への公開はユーザー
- サイトのトップには、自動再生の動画と、動きを減らす設定のときに止める site/public/demo-video.js が既にある
- 流入元は URL の ?ref= で記録される（site/src/lib/referrer.ts）。説明欄のリンクに ?ref=youtube を付ければ分けて数えられる見込み。未確認
- 撮影は「新しいウィンドウ」（⌘N、TASK-963）が入る v1.30.0 の後にする
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 題材と構成の案（上の 1〜4）をユーザーが確認し、決めたことを Notes に残している
- [ ] #2 動画 1 の台本があり、映す機能の動作を v1.30.0 以降の実機で確かめている
- [x] #3 台本の場面を再現するデモ用のリポジトリを、スクリプトで作れる
- [ ] #4 日本語と英語の字幕つきの動画が YouTube で公開されている
- [ ] #5 配布サイトと README の日本語版・英語版から動画を見られる
- [ ] #6 動画の説明欄のリンクから来たアクセスを、ほかの流入元と分けて数えられることを確かめている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
作り方の見直し（2026-12-25、ユーザーの提案を受けて調査）:
- 起票時の分担案は「撮影はユーザー」だったが、撮影・編集・字幕・書き出しまで Claude に任せられる見込み。ユーザーが行うのは、権限の許可、通しで見ての確認、YouTube への公開

確かめたこと（この日の MacBook Pro、Rex の中の Claude Code）:
- 録画: `screencapture -v` の 2 秒の試し録画が 3024x1964 で撮れた。画面収録の権限はある
- 編集: 入っている `ffmpeg` に、字幕の焼き込み（ass / subtitles）、拡大（zoompan）、つなぎ（xfade）がある
- 操作: アクセシビリティの権限が無く、キーとマウスの自動操作はまだできない。システム設定で Rex を許可する（対象が Rex で合っているかは未確認）。別のマシンでは、画面収録とあわせて許可し直す
- 手本: `scripts/capture-screenshots.applescript` が、窓の配置、ショートカット、クリック、設定の固定を自動化している

作り方の案（ユーザーは未承認）:
1. 台本を、場面ごとの「操作・字幕（日英）・秒数」の一覧にする
2. AppleScript で befold を操作し、場面ごとに分けて録画する。失敗した場面だけ撮り直せる
3. マウスを滑らかに動かす道具を足す（今の `scripts/click-at.swift` は瞬間移動する）
4. `ffmpeg` でつなぎ、拡大と字幕を加える
5. 書き出した動画から静止画を抜き、字幕のずれと写り込みを Claude が確かめる。テンポは静止画では分からないので、ユーザーが通しで見る
- 自動で撮るなら、日本語版と英語版でアプリの表示言語も変えられる（起票時の案は、同じ映像に字幕だけ変える形）

気を付けること:
- 撮影中は Mac を触らず、集中モードで通知を止める
- 撮影は befold を終了し、表示設定とセッションを書き換える。先に `defaults export com.degino.befold` で退避し、後で戻す

次の一歩: いきなり 2〜3 分を作らず、「変更ファイルだけに絞り、⌘3 で差分を見る」約 20 秒の試作を作り、質を見てから続けるかを決める。始める条件は、アクセシビリティの許可と、題材・試作へのユーザーの承認

試作と、決まったこと（2026-12-26、ユーザーが 5 版まで見て確認）:

- 主題を「プルリクを手元でレビューする」から「AI が書いたコードを、プッシュする前に手元で確かめる」に変えた。締めの字幕は「しっかり AI スロップなコードを潰して、GitHub へプッシュ!」（ユーザーの文言。表記だけ GitHub に直した）
- 構成（約 49 秒、音なし、日本語字幕）: ターミナルで `befold .` → 変更ファイルだけに絞る（⌃⌘G）→ Markdown の図と表の差分（⌘3）→ CSV の差分 → コードの差分 → 左右に並べる → 5 か所の変更へ順にジャンプ（⇧⌘F、⌘G）→ 締め
- ユーザーの指摘で変えた点: 絞る前の一覧を先に見せる / レンダリングしたままの差分を中心にする / 冒頭を CLI にする / ジャンプは変更箇所を離して画面が動くようにする

道具: `scripts/review-video/`
- `record.sh`: 題材のリポジトリを作り、befold を操作して録画する（約 1 分）。設定とセッションは退避し、失敗しても戻す
- `edit.sh`: ターミナルの場面、寄り、字幕（`captions.ja.ass`）を付けて `.tmp/review-video/review.ja.mp4` に書き出す
- ターミナルの画面は編集で描いた絵。録画では `befold-cli --sidebar <フォルダー>` で開いている

macOS 27 での許可（マシンごとに要る。画面収録とは別）:
- 場所は「システム設定 > プライバシーとセキュリティ > System & App Protection Override」。従来の「アクセシビリティ」は読み上げソフトなどの専用になった
- 対象は `Rex` ではなく `Rex Server`（`~/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app`）。操作できるアプリを befold だけに絞れる。すべてのアプリの操作を許す項目はオンにしなくてよい
- この許可では、befold のメニューと窓を直接操作できるが、System Events とキー入力の送信は使えない。`scripts/capture-screenshots.applescript` はこの許可だけでは動かない

残り:
- 本番は TASK-968（変更ファイルだけで起動する CLI オプション）を入れたリリースの後に撮り、冒頭を 1 行の起動に変える。依存に入れた
- 英語版の字幕と、アプリを英語表示のまま日本語版を撮るか（`record.sh` は英語のメニュー名で操作する）
- 音楽やナレーションを付けるか。テンポと字幕の長さは、ユーザーが通しで見て決める
- 2〜4 の題材と、AC #1 の確認
<!-- SECTION:NOTES:END -->
