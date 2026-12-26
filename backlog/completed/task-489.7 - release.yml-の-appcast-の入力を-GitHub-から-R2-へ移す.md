---
id: TASK-489.7
title: release.yml の appcast の入力を GitHub から R2 へ移す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-20T08:20:29Z'
updated_date: '2026-12-20T08:26:46Z'
labels:
  - distribution
milestone: m-8
dependencies: []
parent_task_id: TASK-489
priority: medium
type: chore
ordinal: 904000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
配信の正は R2 の appcast だが、`release.yml` は固定リリース `appcast`（GitHub）から落とした appcast に新しい item を足し、その結果で R2 を上書きしている。入力と正が別物なので、次の 2 つが起きる。

- `scripts/cleanup-old-dev-releases.sh` と `/release` の取り消し手順は R2 の appcast からだけ item を消す。GitHub 側には残るため、次のリリースで消したはずの item（実体の無い DMG を指す）が復活しうる
- GitHub への appcast アップロードを止められない（ADR 0011 の決定 2 の条件）

2026-12-20 時点では両者は byte 一致しており、実害は出ていない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 appcast の生成が R2 の appcast.xml / appcast-develop.xml を入力にしている
- [x] #2 R2 からの取得に失敗したとき、または item を含まない内容だったとき、appcast を上書きせずジョブが失敗する
- [x] #3 GitHub の固定リリース appcast へのアップロードは続いている（ADR 0011 の決定 2 は未充足）
- [x] #4 配布経路の文書と ADR 0011 が新しい入力元に合っている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
/review-design を 2026-12-20 に実施した結果を反映。

1. 生成の直前に独立したステップを置き、wrangler で R2 の appcast 2 本を生成用ディレクトリへ appcast.xml の名前で取得する。公開 URL は使わない（CDN キャッシュが載り、GET は update_check に記録され、R2 に無いと GitHub へ落ちるため）
2. 取得の失敗と「まだ無い」を区別しない `|| true` をやめ、失敗はジョブ失敗にする。`<item>` の有無も見る（wrangler は失敗時に 0 バイトのファイルを残す。実測）
3. 空 appcast を作る初回用の分岐を消す。入力が必須になり到達しない
4. ビルド前の R2 確認に get を足す。読み取り権限の不足を DMG 公開後ではなく先頭で落とす
5. GitHub へのアップロードは残す（決定 2 は未充足）
6. development.md と ADR 0011 を直す

レビューの要点: 真実の源は R2 に一本化され、R2 だけを直す兄弟経路（cleanup-old-dev-releases.sh、/release の取り消し手順）と揃う。破れたときに落ちるものは 2 の検査。出力の item 数 >= 入力の検査は、generate_appcast が古い版を間引くため採らない。実行順と並行リリース時の競合は従来と同じ。Swift の型グループには触れない。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【検証 2026-12-20】release.yml から取得ステップを抜き出し、--remote を --local に替えて wrangler 4 で実行した。R2 に無い → exit 1、正常 → exit 0 で本番の appcast 2 本と byte 一致、item 無し → exit 1。actionlint も通過。
実際のリリースではまだ動かしていない（タグの push でしか起動しない）。次のリリースでの確認は TASK-489.4 の AC #2 で受ける。
切り替え時点で R2（Worker 経由）と GitHub の appcast は 2 本とも byte 一致しており、移行で失われる item は無い。

訂正: 実リリースでの確認は TASK-489.4 の AC #8 で受ける。計画に書いた「generate_appcast が古い版を間引く」は手元では未確認（ADR 0011 の 2026-09-04 の記録は 3 件、2026-12-20 の実測は 8 件）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
appcast 生成の入力を GitHub の固定リリースから R2 へ移した。R2 の appcast からだけ item を消す経路（dev リリースの掃除、/release の取り消し手順）の結果が、次のリリースで巻き戻らなくなる。取得の失敗や item の無い appcast ではジョブを落とし、R2 の上書きを防ぐ。ビルド前の R2 確認には読み取りを足した。GitHub へのアップロードは ADR 0011 の決定 2 が未充足なので残した。実リリースでの確認は残っており、TASK-489.4 の AC #2 で行う。
<!-- SECTION:FINAL_SUMMARY:END -->
