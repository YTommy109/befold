<!-- markdownlint-disable MD033 -->
<!-- MD033/no-inline-html: GitHub の README はヒーロー画像の中央寄せ・スクリーンショットの
     幅指定・機能一覧の折りたたみに inline HTML を要する（Markdown 記法では表現できない）。
     このファイルは GitHub の表示専用なので、ここだけ許可する。 -->

<div align="center">

# befold

**開く。すぐ描かれる。それだけ。**

Mermaid / Markdown / SVG / HTML / CSV / 画像 / PDF / ソースコードを開くだけで即座にレンダリングする、
macOS ネイティブのファイルビューアです。ライブリロード・あいまいファイル検索・git 差分表示を備えています。

[![Release](https://img.shields.io/github/v/release/YTommy109/befold?label=release&color=0a7)](https://befold.degino.com/download?ref=readme)
[![macOS 14.2+](https://img.shields.io/badge/macOS-14.2%2B-000?logo=apple&logoColor=fff)](#動作要件)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[**ダウンロード**](https://befold.degino.com/download?ref=readme) ·
[**紹介ページ**](https://befold.degino.com/?ref=readme) ·
[English README](README.md)

<img src="site/public/images/screenshot-1.png" alt="befold で表示した Mermaid のフローチャート（サイドバー表示あり）" width="900">

</div>

---

## なぜ befold か

プレビューの手段は、たいてい何かを諦めることになります。そのエディタでしか動かないプラグインか、
手で更新するブラウザのタブか、手元のファイルを貼り付ける Web サービスか、のどれかです。

befold は、ただファイルを開くだけの単体の macOS アプリです。プロセス内でレンダリングし、
ファイルを監視して、保存した瞬間に描き直します。エディタもサーバーもアップロードも要りません。

## 安全に読める — ローカル完結

描画はすべて手元で行い、開いた文書について何かが外へ出ることはありません。

- **文書を送信しない。** befold が通信するのは、アップデートの確認とダウンロードのときだけです。
  サーバーは利用状況の集計のためにこれらの通信を記録します（アプリのバージョン、おおよその地域など。
  IP アドレスそのものは保存しません）が、ファイルの中身も名前もパスも含みません。
- **文書の側からも外へ出させない。** レンダリング中のページからの `http(s)://` と
  `ws(s)://` のリクエストを `WKContentRuleList` で遮断するため、文書に埋め込まれた
  リモート画像・トラッキング用の画像・Web フォント・外部スクリプトは読み込まれません。
- **開いた HTML のスクリプトは実行しない。** HTML の直接表示では JavaScript を無効にし、
  Markdown は `script-src 'self'` のもとで DOMPurify を通します。
- **ファイルを書き換えない。** 開いたファイルへの書き込み経路はありません。git 連携は
  リポジトリを読むだけで、フックもフィルタも実行しません。

`befold.app` は Developer ID で署名し、notarize と staple 済みで、アップデートは Ed25519 の署名で
検証します。なお befold 本体はサンドボックスではありません（サンドボックスなのは QuickLook
拡張のほうです）。

## こんなときに使う

**AI コーディングエージェントの出力をその場で確認する。**
エージェントは Mermaid の図や Markdown の仕様書を次々に吐き出します。`befold docs/design.mmd` で
レンダリング済みの状態で開いておけば、エージェントが書き換えるたびにウィンドウが自動で描き直されます。
mermaid.live に貼り直す必要はありません。

**ターミナルで完結する環境に、プレビューペインを足す。**
Claude Code や Codex、vim、素のシェルで作業していると、そもそも開けるプレビューペインがありません。
befold がそのペインになります。`befold spec.md` を一度実行してウィンドウをターミナルの隣に置けば、
保存のたびに描き直されます。読むだけなので、他のツールとファイルを取り合いません。

**知らないリポジトリを読み解く。**
`⌘P` でツリー内のどのファイルにもあいまい検索で飛べます。`⌘+クリック` でリンクや参照先ファイルを開き、
`⌘[` / `⌘]` で履歴を行き来できます。IDE に期待する移動手段が、設定不要のビューアにあります。

**変更を差分で読む。**
git リポジトリ内であれば、`⌘3` で差分を表示します。ソース表示では一列または左右に並べて、
Markdown と CSV ではレンダリング表示のまま追加・削除されたブロックを色分けして示します。
比較基準はこのブランチでの変更・スタック全体・未コミットの変更から選べ、変更されたファイルは
サイドバーに印を付けたり、それだけに絞り込んだりできます。

**Finder から、何も開かずにプレビューする。**
QuickLook 拡張を同梱しているので、Mermaid・Markdown・CSV・HTML・SVG・ソースコードのファイルに
スペースキーを押すだけでレンダリング結果が出ます。

## 表示できるもの

| | |
|---|---|
| <img src="site/public/images/screenshot-3.png" alt="befold の Markdown プレビュー" width="380"><br>**Markdown** — GitHub 風スタイル、コードブロックはハイライト付き | <img src="site/public/images/screenshot-1.png" alt="befold で表示した Mermaid のフローチャート" width="380"><br>**Mermaid** — フローチャート / シーケンス / クラス / ER / 状態遷移 |
| <img src="site/public/images/screenshot-2.png" alt="befold で表示した SVG の図" width="380"><br>**SVG・画像** — PNG / JPEG / GIF / WebP / BMP / ICO / PDF も | <img src="site/public/images/screenshot-4.png" alt="befold で表示した CSV の表" width="380"><br>**CSV / TSV** — 表として描画、大きなファイルは段階描画 |
| <img src="site/public/images/screenshot-5.png" alt="befold のソースコード表示" width="380"><br>**ソースコード** — 30 言語・50 拡張子、`⌘2` で切替 | <img src="site/public/images/screenshot-7.png" alt="befold のソース表示に並べた git の差分" width="380"><br>**git 差分** — 一列または左右に並べて表示、`⌘3` で切替 |
| <img src="site/public/images/screenshot-6.png" alt="befold の Quick Open パネル" width="380"><br>**Quick Open** — `⌘P` であいまい検索、キーボードだけで開く | <img src="site/public/images/screenshot-8.png" alt="befold のサイドバーに出る変更ファイルの git ステータス" width="380"><br>**git ステータス** — 変更されたファイルをサイドバーに表示 |
| <img src="site/public/images/screenshot-12.png" alt="befold で Markdown をレンダリングしたまま表示した差分。削除したブロックが赤、追加したブロックが緑" width="380"><br>**Markdown の差分** — 見出し・表・図を描画したまま変更を読める | <img src="site/public/images/screenshot-13.png" alt="befold で CSV を表のまま表示した差分。削除したレコードが赤、追加したレコードが緑" width="380"><br>**CSV / TSV の差分** — 削除・追加したレコードを表の中で色分け |

## 動作要件

macOS 14.2 (Sonoma) 以降が必要です。

## インストール

1. [最新版をダウンロード](https://befold.degino.com/download?ref=readme)
2. DMG を開き、`befold.app` を `/Applications` にコピーして起動

## コマンドラインからの利用

アプリメニューの「コマンドラインツールをインストール」を実行すると、ターミナルから `befold` コマンドで
ファイル/フォルダーを開けるようになります。

```bash
befold path/to/diagram.mmd     # ファイルを開く（複数指定するとそれぞれ別ウィンドウで開く）
befold path/to/dir             # フォルダーを一覧の窓で開く
befold --check path/to/file    # 開かずに、開けるファイルかどうかだけを判定する
befold --bookmark path/to/file # 開かずにブックマークへ追加する
befold --help                  # 利用可能なオプションを表示
```

開き方の表示オプションも指定できます（`--line-numbers` / `--no-line-numbers`、
`--sidebar` / `--no-sidebar`、`--source` / `--preview` / `--diff`、
`--sort folders-first|alphabetical`、`--hidden-files` / `--no-hidden-files`、`--changed-only` / `--no-changed-only`、`--new-window`（開いているウィンドウを再利用せず新しいウィンドウで開く）。
`--changed-only` は、サイドバーを変更のあるファイルと、それを含むフォルダーだけに絞ります（変更の有無はウィンドウの比較基準との差で、既定は親ブランチ）。`befold --changed-only .` で、フォルダーを絞り込んだ一覧で開けます。
働くのは Git リポジトリの中だけで、外では警告を出して全件を表示します。
`--line N` はソース表示で N 行目へスクロールした状態で開きます（パスは 1 つだけ。末尾を超える行は最終行になります）。
`--diff` は git 差分表示で開き、そのウィンドウでファイルを切り替えても差分を出し続けます。`--compare parent-branch|default-branch|head` で比較基準を選べます
（`--compare` は、パスがすべてフォルダーのとき以外は `--diff` とセットで指定します）。これらは開くファイルに
対する指定なので、パスと一緒に渡してください（既に開いているファイルを指定した場合は、そのウィンドウへ反映されます）。
フォルダーに対しては、文書向けの指定（`--source` / `--preview` / `--diff`、`--line-numbers`、`--line`）は警告を出して無視します。
ハイフンで始まるパスを開くときは `--` の後ろに置いてください（例: `befold -- -notes.md`）。

`--check` / `--bookmark` はウィンドウを開かないため、互いに、また上記の表示オプションとは併用できません。
終了コードは、成功が `0`、失敗（開けない・ブックマークできないパスがある、アプリの起動に失敗）が `1`、
引数エラーが `64` です。

`befold` コマンドは `/Applications/befold.app` 内の実行ファイルへの symlink です。
アプリを `/Applications` 以外へ移動した場合は、再度「コマンドラインツールをインストール」を実行してください。

<details>
<summary><b>機能の一覧</b></summary>

### 表示

- **対応フォーマット**: Mermaid (.mmd / .mermaid) / Markdown (.md / .markdown) / SVG / HTML (.html / .htm) / CSV / TSV をレンダリング表示します。XML はスタイルシート（`<?xml-stylesheet?>` の指定、同名の `.xsl`、法令標準 XML なら同梱のもの）が見つかれば XSLT で変換して表示し、無ければソース表示します。PNG / JPEG / GIF / WebP / BMP / ICO / PDF を表示し、30 言語（50 拡張子）はシンタックスハイライト付きでソース表示します
- **表示モード**: ⌘1 でレンダリング、⌘2 でソース（⌘U で両者を切替）、⌘3 で git 差分を表示します。⌘L で行番号を表示切替できます
- **git 差分**: 一列表示と左右並列表示を `⌘\` で切り替え、変更行の中の差分は単語単位で強調します。Markdown と CSV/TSV はレンダリング表示のままでも変更を示します。比較基準（このブランチでの変更・スタック全体・未コミットの変更）はウィンドウごとに表示メニューの「比較基準」から選べます
- **ライブリロード**: ファイルを保存すると自動でプレビューが更新されます（0.2s デバウンス）
- **大きなファイルの段階描画**: Markdown / CSV・TSV / XML / ソースコードは先頭から順に読み込んで描画するため、巨大なファイルでも待たされません
- **表**: CSV/TSV の列幅をドラッグや自動調整で変えられ、数値は右寄せで桁区切りも付けられます
- **PDF**: 連続スクロール・検索に対応し、ページ表示にページ番号を打ち込んで移動できます
- **ズーム**: ⌘+ / ⌘- / ⌘0 で拡大・縮小・等倍に戻せます
- **ページ内検索**: ⌘F で検索し（大文字小文字の区別・単語単位・正規表現を指定可能）、⌘G / ⇧⌘G で前後の一致へ移動できます
- **ジャンプ**: ⇧⌘F でジャンプバーを開き、Markdown の見出し・差分の変更箇所・コードの定義を ⌘G / ⇧⌘G で順にたどれます
- **スライドモード**: サイドバーの右クリックメニューの「スライドモードで開く」で、文書を 16:9 の別ウィンドウに全面表示します。スペースキーか ↓ で次のファイル、↑ で前のファイルへ移ります
- **Finder クイックルック**: QuickLook 拡張を同梱しているので、Mermaid / Markdown / CSV・TSV / HTML / SVG / ソースコードは Finder でスペースキーを押すだけでアプリを開かずにプレビューできます

### ファイルの行き来

- **サイドバー**: ⌘S で開閉します。フォルダーをリストまたはツリー（⌃⌘T）で表示し、フォルダー優先／アルファベット順の並び替え、名前での絞り込み、⌃⌘H での不可視ファイルの表示切替、⌃⌘G での変更ファイルだけの表示ができます。git リポジトリ内なら、相対パスの基準をリポジトリルートに合わせます。右クリックメニューから、新しいタブやウィンドウで開く、パスや GitHub / GitLab / Bitbucket のリンクをコピーする、Finder で表示する、ができます
- **フォルダー**: フォルダーを開くと、その一覧（変更日・サイズ・種類つき）を専用のウィンドウに表示します
- **Quick Open**: ⌘P でパスをあいまい検索し、キーボードだけでファイルを開けます
- **ファイル参照ジャンプ**: ⌘+クリックでリンクや参照先ファイルを開けます。⌘[ / ⌘]（または二本指スワイプ）で戻る・進むができます
- **ブックマーク**: ⌘D でよく開くファイルに印を付け、ブックマークメニューから開き直せます。「ブックマークを編集…」（⇧⌘D）で名前を付けたり、グループに分けたりできます
- **最近使った項目 / リポジトリ**: 直近のファイルに加え、リポジトリ単位でも前回のタブ構成ごと開き直せます

### ウィンドウとアプリ

- **タブ & セッション復元**: macOS ネイティブタブに対応し（⌘T で空のタブ、⌘N で新しいウィンドウを開く）、前回のウィンドウ・タブ構成を自動で復元します
- **印刷 / PDF として保存**: ⇧⌘P で文書全体を印刷できます
- **設定**（⌘,）: ソース表示のコードフォントのファミリーとサイズ、CSV/TSV の数値の桁区切りと負数の表示を変更できます
- **言語・動作環境**: 英語と日本語に対応し、Apple シリコンと Intel の Mac でネイティブに動作します
- **アプリ内アップデート**: 新バージョンを通知し、ワンクリックで更新できます
- **ヘルプ**: 機能説明・キーボードショートカット一覧・AI コーディングエージェント連携の手引きをヘルプメニューから参照できます

</details>

## 謝辞

befold の表示機能は、以下のオープンソースライブラリに支えられています。作者と貢献者の皆さんに感謝します。

| ライブラリ | 役割 | ライセンス |
| --- | --- | --- |
| [Mermaid](https://github.com/mermaid-js/mermaid) | Mermaid ダイアグラムのレンダリング | MIT |
| [markdown-it](https://github.com/markdown-it/markdown-it) | Markdown のパースとレンダリング | MIT |
| [highlight.js](https://github.com/highlightjs/highlight.js) | ソース表示のシンタックスハイライト | BSD-3-Clause |
| [DOMPurify](https://github.com/cure53/DOMPurify) | レンダリング前の HTML サニタイズ | Apache-2.0 / MPL-2.0 |
| [github-markdown-css](https://github.com/sindresorhus/github-markdown-css) | Markdown 表示のスタイル | MIT |
| [Sparkle](https://github.com/sparkle-project/Sparkle) | アプリ内アップデート | MIT |
| [swift-argument-parser](https://github.com/apple/swift-argument-parser) | `befold` コマンドの引数解析 | Apache-2.0 |
| [libgit2](https://github.com/libgit2/libgit2) | git 差分・ステータスの取得 | GPLv2 with linking exception |

各ライブラリのライセンス全文は [THIRD_PARTY_LICENSES.md](BefoldApp/BefoldKit/Resources/THIRD_PARTY_LICENSES.md) に収録しており、
同ファイルは befold.app にも同梱されています。

## ライセンス

MIT です（[LICENSE](LICENSE) を参照してください）。
