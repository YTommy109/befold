---
id: TASK-940
title: 紹介サイトと README のスクリーンショットを現行 UI で撮り直し、足りない画面を追加する
status: Done
assignee:
  - '@claude'
created_date: '2026-12-06T07:16:38Z'
updated_date: '2026-12-06T07:58:46Z'
labels:
  - site
milestone: m-12
dependencies: []
references:
  - site/public/images
  - site/src/views/landing-screenshots.ts
  - README.md
  - README.ja.md
priority: medium
type: docs
ordinal: 867000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
紹介サイトと README のスクリーンショット（site/public/images の screenshot-1〜11 は 2026-10-09 の #729、usecase-* は 2026-08-23〜24 の撮影）が、その後の UI 変更に追いついていない。実例: screenshot-7（Git Diff）のツールバーは v1.27.0 より前の 3 つ並びの表示モード切替で、現行の [レンダリング | ソース] のセグメントと差分ボタン・差分レイアウトボタンの構成と違う（2026-12-06 に目視で確認）。ほかにも v1.26.0 のタブバー既定非表示、v1.26.2 のフォルダー一覧の窓など、画面の見た目が変わった変更がある。また #729 以降の機能（Markdown・CSV/TSV のレンダリング差分 #792、フォルダー一覧 #737・#796、空タブと複数ファイルのドロップ #750、幅の広い CSV #748、YAML フロントマターの折りたたみ #803）は画像が 1 枚も無い。ユーザーから「古いスクショを置き換え、足した方がいいものも足したい」と要望があった（2026-12-06）。画像の参照元は site/src/views/landing-screenshots.ts（トップのカルーセル）、README.md / README.ja.md、site/content の記事（usecase-*）、landing.tsx の QuickLook 動画（quicklook-demo.*）、OGP（ogp.png）。トップの構成の作り直し（どの訴求点をどの画像・動画で見せるか）は TASK-939 が扱う。こちらは素材の更新と追加を受け持つ。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 既存の画像（screenshot-1〜11、usecase-*、quicklook-demo の poster・動画、ogp）を現行版と見比べ、置き換えるか・そのままにするかと、その理由が Notes に記録されている
- [x] #2 置き換えると判断した画像が現行の UI で撮り直され、参照元（landing-screenshots.ts、README 英日、site/content の記事）で表示が崩れていない
- [x] #3 追加する画面の候補を挙げてユーザーと合意し、合意したものが載せる場所（トップのカルーセル・/features・README・記事のどれか）とともに追加されている
- [x] #4 撮り直し・追加した画像の alt テキストとキャプションが、画像の内容と一致している（日英）
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
画像ごとの判断（2026-12-06、befold 1.27.2 = UI は 1.27.3 と同じ。1.27.3 は CLI のみの変更）
- 撮り直し: screenshot-1〜8・10・11 / usecase-review-* 3 枚 / usecase-medical-tsv・receipt・readme / ogp（素材 site/tools/ogp-screenshot.png）。理由: どれも v1.27.0 より前のツールバー（差分ボタン・差分レイアウトボタンが無い）が写っている
- 据え置き: screenshot-9（スライド窓。ツールバーもサイドバーも無く UI 変更の影響なし）、usecase-medical-scan-ja/en（iPhone のファイル App で befold が写らない）、quicklook-demo の poster・mp4・gif（Finder の QuickLook パネルで、befold の窓 UI が写らない。パネル右下の版表記は 1.23.1-dev だが描画結果は現行と同じ）
- 追加（ユーザーと合意: 4 つすべて）: screenshot-12 Markdown のレンダリング差分 → カルーセル・README・/features / screenshot-13 CSV のテーブル差分 → カルーセル・README・/features / screenshot-14 フォルダー一覧の窓 → /features / screenshot-15 幅の広い CSV → /features
- 撮影は scripts/capture-screenshots.applescript に全部（usecase と OGP 素材も）載せた。被写体は make-git-demo-repo.sh（docs/ に design.md・benchmarks.csv・benchmark-runs.csv を追加）、新規 make-review-demo-repo.sh（#584 の作業中状態を git オブジェクトから再現。views 11 ファイル中 4 変更で記事本文と一致）、新規 make-ogp-demo-docs.sh（旧素材の被写体が残っていなかったので同じ構成で作成）、既存 make-medical-sample.py
- スクリプトの現行 UI 追随: 表示モードは永続化されなくなった（TASK-565）ので ⌘N をやめ CLI の --diff / --source を使う。--diff はソース側で開き、--source/--preview と排他なので、レンダリング差分は --diff 後に ⌘1。行番号・ツリー表示・並び順・変更のみ・差分レイアウトを撮影ごとに defaults で固定（手元の設定で絵が変わっていた）。外観（ライト/ダーク）も対象ごとに切り替えて終了時に戻す
- 気づいた点（未対応・範囲外）: ogp-template.html の『macOS 14+』は最低対応 OS（14.2）と厳密には合わない

再確認（2026-12-06）: screenshot-9 は現行版で撮り直しても旧画像と同じ絵（スライド窓の手順も現行版で動作）だったので旧ファイルを据え置いた。screenshot-7 は行番号を固定する前のパイロット画像になっていたので撮り直した。

据え置きの範囲をユーザーが確認（2026-12-06）: screenshot-9・usecase-medical-scan-ja/en・QuickLook の動画/ポスター/GIF はこのまま据え置く。最終コミットの状態で vitest 440 件・lint・format・tsc・markdownlint 通過と全画像の寸法を再確認済み。

ユーザーが完了を確認（2026-12-06）: 追加 4 画面の載せ先（12・13 はカルーセル・README 英日・/features、14・15 は /features）を HEAD で照合したうえで Done を了承。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ツールバーが写る画像（screenshot-1〜8・10・11、記事用 usecase 6 枚、OGP）を現行 UI で撮り直し、Markdown・CSV のレンダリング差分、フォルダー一覧、幅の広い CSV の 4 画面を追加した（12・13 はカルーセル・README 英日・/features、14・15 は /features）。/features では FEATURE_SECTIONS の項目に任意の images を足し、説明の下に figure を描く。撮影は capture-screenshots.applescript に集約し、被写体はスクリプトで再現できるようにした（記事用の差分は #584 当時の状態を git オブジェクトから再現）。CSV の題材は数値の桁数をばらした（全行同じ桁数の列は固定長コードとみなされ桁区切りが付かないため）。検証: 全画像を目視、sips で寸法を確認（1280×800 / 1512×949 / OGP 1200×630）、site の vitest 全 18 ファイル 440 件通過（/features の画像と日英 alt のテストを追加）、lint・format・tsc・markdownlint 通過、wrangler dev 上のブラウザでカルーセルの新スライド（CSV Diff ほか）・記事の画像・/features を確認、ヘッドレス Chrome の狭幅で記事画像が幅に収まることを確認。screenshot-9 は現行版で撮り直して旧画像と同じ絵だったため、旧ファイルを据え置いた。
<!-- SECTION:FINAL_SUMMARY:END -->
