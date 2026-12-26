---
description: /cleanup-dev-releases — 古い dev リリースの一括削除
disable-model-invocation: true
---

# /cleanup-dev-releases — 古い dev リリースの一括削除

引数: $ARGUMENTS（しきい値バージョン、例: `1.19.0`。`--dry-run` を先頭に付けると削除せず対象一覧のみ表示）

削除は取り消せないので、必ず次の順で進めてください。

1. `--dry-run` を付けて実行し、対象一覧をそのままユーザーに示す。引数に `--dry-run` が
   無くても、ここから始める

   ```bash
   scripts/cleanup-old-dev-releases.sh --dry-run <しきい値バージョン>
   ```

2. 引数に `--dry-run` があるか、対象が無ければ、ここで終える
3. 一覧の対象を削除してよいかをユーザーに尋ね、承認を待つ。コマンドを呼ばれたことは承認とみなさない
4. 承認を得たら、同じしきい値で削除し、出力をそのままユーザーに報告する

   ```bash
   scripts/cleanup-old-dev-releases.sh <しきい値バージョン>
   ```

対象の洗い出し（R2 を正として直接列挙）・GitHub Release／タグの削除・
R2 オブジェクトの削除・appcast.xml / appcast-develop.xml の該当 item 削除は
すべてスクリプト内で決定論的に行われます。

スクリプトが「トークンが見つかりません」で終了した場合は、
`site/README.md`「古い dev リリースの一括削除」節の手順で
Cloudflare API トークンを作成するようユーザーに案内する（勝手に作成しない）。

スクリプトがエラーで終了した場合は、エラーメッセージを報告して終了する
（勝手にリカバリーを試みない）。
