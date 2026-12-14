---
id: TASK-950
title: CLI から本体への通信を LaunchServices 経由の単一経路にできるか調べる
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T01:32:49Z'
updated_date: '2026-12-14T12:25:39Z'
labels:
  - design-audit
dependencies: []
documentation:
  - docs/dev/cli-launch.md
priority: low
type: spike
ordinal: 881000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で挙がった指摘。CLI から本体への通信は、本体が起動中なら Distributed Notification を送って ACK を 0.5 秒 × 最大 20 回待ち、受信側で `CLIRequestDeduplicator` が重複を除く。未起動なら `open -a` で起動し、`runningInstance()` を 0.1 秒間隔で 10 秒ポーリングしてから転送する。経路が 2 本あり、受信側は `AppDelegate.init` で先に購読しておくことに依存している。`--bookmark` は本体が未起動だと CLI がアプリの UserDefaults ドメインへ直接書くため、`BookmarkStore` が BefoldKit に置かれている。この方式を選んだ理由を記した ADR は無い。返信付き Apple Event や URL scheme で、起動・待ち合わせ・キューイングを OS に任せられるかは未検証。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 返信付き Apple Event・URL scheme など候補の方式について、起動済み・未起動の両方で要求が 1 回だけ確実に届くかを実測した結果が Notes にある
- [x] #2 移行するかどうかの結論と理由が記録されている（移行するなら ADR を起こす）
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. befold と別バンドル ID の使い捨てプローブアプリ（独自 AE 返信・URL scheme・odoc の各受け口が受信を 1 行ずつログへ追記）と、バンドルを持たない送信 CLI を .tmp/ に作る
2. 方式 × 状態（起動済み / 未起動 / 未起動で 2 本同時）を各 20 回以上送り、受信件数・未起動時の挙動・TCC の扱い・CLI 側で到達を確認できるかを測る
3. 実測を Notes に記録し、移行の可否を結論づける（移行するなら ADR、しないなら cli-launch.md に理由を残す）
4. プローブの LaunchServices 登録を外して片付ける。本体コードは変えない
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 実測（2026-12-14 / macOS 27.2.1 (26B131)）

### 方法
- befold と別バンドル ID の使い捨てプローブ（dev.befold.probe950。独自 AE の返信付きハンドラを AppDelegate.init 相当で登録、URL と odoc は application(_:open:)。applicationWillFinishLaunching で 1 秒眠らせて重い起動を模す）を .tmp/ に作り、受信のたびにログへ 1 行追記した。
- 送信側は befold-cli と同じく、バンドルを持たない素の実行ファイル（ad-hoc 署名、async main）。親プロセスは Warp → zsh → claude → zsh。行列は Bash ツールのサンドボックス外で実行。
- 状態ごとに: 未起動（毎回 kill）20 回、起動済み 20 回、未起動で CLI を 2 本同時に起動 10 組。受信件数を要求 ID ごとに数えた。計測後、lsregister -u で登録を外しバンドルを削除済み。

### 結果（受信件数は要求ごと）
| 方式 | 未起動 | 起動済み | 未起動・2 本同時 | TCC | CLI が到達を知れるか |
|---|---|---|---|---|---|
| 返信付き独自 AE（sendEvent .waitForReply、宛先はバンドル ID） | 起動しない。20/20 が即 -600 | 20/20 が 1 件・返信あり | （起動しない） | 要同意 | 返信で知れる |
| 起動してから返信付き AE（openApplication → sendEvent） | 19/20 | 20/20 | 9/10 組 | 要同意 | 返信で知れる |
| OpenConfiguration.appleEvent に独自 AE を載せて openApplication | 20/20 が 1 件 | 20/20 | 10/10 組・プロセス 1 つ | 要同意。未同意なら黙って捨てる | 知れない（完了は起動の通知だけ） |
| URL scheme を open(_:withApplicationAt:) | 20/20 が 1 件 | 20/20 | 10/10 組・プロセス 1 つ | 不要 | 知れない |
| ファイルを open(_:withApplicationAt:)（odoc） | 20/20 が 1 件 | 20/20 | 10/10 組・プロセス 1 つ | 不要 | 知れない |

- 「起動してから AE」の未着 3 件はどれも所要 0.002 秒・launchError 無しで、kill 直後に NSRunningApplication が終了済みプロセスを返して起動を飛ばした計測手順側の競合。イベントの取りこぼしではない。ただし実装しても同じ競合を処理する必要がある。
- URL・odoc は、送信側の完了（約 0.1 秒）が受信（起動後約 1.1 秒、didFinishLaunching の直前）より先に返る。
- 宛先の固定: Probe 用 scheme の URL を withApplicationAt で ProbeB に向けると ProbeB に届いた。現行の open -a <bundlePath> と同じく、CLI が自分のバンドルへ宛先を固定できる。

### TCC（Automation）
- 返信付き AE の初回送信で同意ダイアログが出た。要求元は CLI ではなく端末アプリ（「"Warp" が "ProbeC" を制御するアクセスを要求しています」「A program in Warp wants to use AppleScript.」。ユーザーのスクリーンショットで確認）。応答まで送信がブロックし、15 秒タイムアウトでは -1712、待てば 7〜12 秒で返信付きで届いた。同意は端末アプリ × 宛先アプリごとなので、Terminal・iTerm・VS Code・ssh 経由などそれぞれで初回に要る（ssh 経由など同意できない環境の挙動は未確認）。
- OpenConfiguration.appleEvent は、未同意の宛先（ProbeB）に対してダイアログも出さず、未起動・起動済みのどちらでも黙って捨てた。openApplication の完了は成功（pid あり）を返した。同じ宛先へ返信付き AE で同意だけを反転させると、未起動・起動済みとも 6/6 届いた。初回の Probe で未起動時に届かなかったのも同意前だったため。Apple のドキュメント（「起動済みのときだけ送る」）は、同意後に未起動でも 20/20 届いた実測と食い違う。
- URL・odoc は未同意の ProbeB にも届いた（TCC の対象外）。
- 未確認: 実 CLI は Developer ID 署名でアプリバンドル内にある。署名の違いで TCC の扱いが変わるかは測っていない（befold-cli で同じ送信を試せば確かめられる）。
- 片付けの残り: システム設定 > プライバシーとセキュリティ > オートメーション の Warp の下に Probe の項目が残る（tccutil reset は全項目を消すので使っていない）。

## 結論: 移行しない（ADR は起こさない。理由は docs/dev/cli-launch.md の「LaunchServices 経由の方式を採らない理由」節に残した）
- Apple Event 系 2 方式は、端末アプリごとに Automation の同意が要る。返信付き AE は未起動では起動しないので、起動して待つ段も残る。OpenConfiguration.appleEvent は未同意だと黙って捨て、送信側は成功を返す（現行の ACK が防いでいる無言失敗そのもの）。
- 単一経路にできるのは URL scheme だけ（TCC 不要・毎回 1 件）。ただし到達を CLI が知る手段が無い。現行の「届かなければ終了コード 1」を保つには ACK の待ち受けが残るので、経路は 1 本にならない。scheme の登録で、任意の呼び出し元から開く・ブックマークする入口も増える。--bookmark は未起動時に GUI を起動する挙動に変わる。
- odoc は表示オプションとブックマーク要求を運べない。
- このため BookmarkStore を BefoldCore に置く理由（未起動時に CLI が直書きする）も現状のまま残る。

## 訂正（同日）
- 結論の URL scheme の理由を訂正する。「ACK が残るので経路は 1 本にならない」は不正確。正しくは、ACK を残す URL 案で消えるもの（起動待ちのポーリング・20 回の再送・CLIRequestDeduplicator・AppDelegate.init での先行購読への依存。監査の指摘 4 点のうち 3 点）と、増えるもの（scheme の登録で任意のアプリ・ブラウザが表示オプション付きの open やブックマーク追加を送れること。ファイルを開くだけなら今も odoc でできる／--bookmark が未起動時に GUI を起動する挙動変更／更新途中の新旧 CLI と本体の互換）の比較で、増えるものが見合わないと判断して見送った。この判断はユーザーに確認中。cli-launch.md も同じ形に直した。
- 表の「返信付き独自 AE・起動済み 20/20」は、ae 単体の計測ではなく「起動してから AE」の起動済みセル（同じ sendWithReply を通る）の数字。ae 単体は同意後の起動済みで 2 回（ProbeB・ProbeC）返信付きで届いたことだけを確かめた。
- 「起動してから AE」の -600 の 3 件の根拠は、所要 0.002 秒・launchError 無し・ペアの回は直後のプロセス数 0 の 3 点。recv.log は後の計測で上書きしたため init 行は確かめていない。「NSRunningApplication が終了済みプロセスを返した」は推定。

- 2026-12-14: ACK を残す URL scheme 案を見送る判断を、ユーザーが承認した（上の「ユーザーに確認中」は解消）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
CLI → 本体の通信を LaunchServices 経由の単一経路にできるかを、使い捨てのプローブアプリで実測した（返信付き独自 AE・起動してから AE・OpenConfiguration.appleEvent・URL scheme・odoc の 5 方式 × 未起動 20 回／起動済み 20 回／未起動で 2 本同時 10 組）。到達回数は同意済みならどの方式もほぼ毎回 1 件だった。一方、AE 系は端末アプリごとの Automation 同意が要り、OpenConfiguration.appleEvent は未同意だと黙って捨てる。URL scheme は到達確認を失い、信頼境界が広がる。このため移行しないと結論づけ、理由を docs/dev/cli-launch.md に追記した。本体コードは変えていない。未確認: Developer ID 署名の実 CLI で TCC の扱いが変わるか、ssh など同意できない環境での挙動。
<!-- SECTION:FINAL_SUMMARY:END -->
