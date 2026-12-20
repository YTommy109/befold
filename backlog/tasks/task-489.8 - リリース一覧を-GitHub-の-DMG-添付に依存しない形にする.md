---
id: TASK-489.8
title: リリース一覧を GitHub の DMG 添付に依存しない形にする
status: To Do
assignee: []
created_date: '2026-12-20T08:20:33Z'
labels:
  - distribution
  - site
milestone: m-8
dependencies: []
parent_task_id: TASK-489
priority: low
type: chore
ordinal: 905000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ADR 0011 の決定 1（新規リリースでの DMG 添付をやめる）は「切れる対象: なし」としているが、2026-12-20 の確認で誤りと分かった。`site/src/lib/github.ts` の `toStableRelease` は DMG が添付されていないリリースを一覧から除くため、添付をやめると以後の stable が配布サイトの `/releases` に出なくなる。

同じファイルの `latestDMG`（`/download` で R2 の latest.json が無いときの退避先）も添付に依存しており、添付が無ければ GitHub のリリースページへ送る。

v1.3.3 以前は実ファイル名が `mmdview-<tag>.dmg` で現在の規約と違い、R2 に無い旧版は今も GitHub から配っている（`fallback=archive-dmg` は 2026-12-20 までに 3843 件）。この 2 つは維持する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 DMG が添付されていない stable リリースでも、R2 に DMG があれば /releases に表示されダウンロードできる
- [ ] #2 既存の旧版（mmdview 名のもの、R2 に無いもの）の表示とダウンロードは変わらない
- [ ] #3 配布物がどこにも無いリリースは一覧に出ない
- [ ] #4 上の 3 つをテストが検査している
<!-- AC:END -->
