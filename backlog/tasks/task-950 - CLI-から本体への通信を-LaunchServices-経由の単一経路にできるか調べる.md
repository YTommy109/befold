---
id: TASK-950
title: CLI から本体への通信を LaunchServices 経由の単一経路にできるか調べる
status: To Do
assignee: []
created_date: '2026-12-12T01:32:49Z'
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
- [ ] #1 返信付き Apple Event・URL scheme など候補の方式について、起動済み・未起動の両方で要求が 1 回だけ確実に届くかを実測した結果が Notes にある
- [ ] #2 移行するかどうかの結論と理由が記録されている（移行するなら ADR を起こす）
<!-- AC:END -->
