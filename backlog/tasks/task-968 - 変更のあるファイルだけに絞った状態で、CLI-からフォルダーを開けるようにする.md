---
id: TASK-968
title: 変更のあるファイルだけに絞った状態で、CLI からフォルダーを開けるようにする
status: To Do
assignee: []
created_date: '2026-12-25T15:30:59Z'
labels:
  - cli
milestone: m-10
dependencies: []
references:
  - BefoldApp/BefoldCLI/OpenCLIOptions.swift
  - BefoldApp/befold/App/CLIDisplayOverrides.swift
  - BefoldApp/befold/App/ViewerDisplayOptionsApplier.swift
  - docs/dev/cli-launch.md
  - TASK-540
  - TASK-700
priority: medium
type: feature
ordinal: 916000
workflow_history:
  - at: '2026-12-25T15:31:01Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
レビューしたいフォルダーで 1 行打つと、変更のあるファイルだけが並んだ窓が開くようにする（2026-12-26 のユーザーの提案。紹介動画 TASK-964 の冒頭を、GUI の操作ではなく CLI から始めたい）。今は `befold .` で開いてから ⌃⌘G を押す必要がある。

オプション名の案: `--changed-only` / `--no-changed-only`（Claude の案。TASK-540 では `--changed-files-only` だった）。

## 一度取りやめた経緯

TASK-540（アーカイブ済み）が `--diff` と `--changed-files-only` をまとめて扱い、2026-08-22 に取りやめている。理由は、差分表示が状態に依存し、起動時の指定が「指定したのに効かない」になりやすいことと、動機が無くなったこと。「覆すなら、状態に依存する指定を CLI がどう扱うかから決める」と書かれている。

その後 `--diff` は TASK-700 で CLI に入り、TASK-941 で「窓の値を立てるだけで、効くかは窓が決める」形になった。絞り込みも窓ごとの値なので、同じ形にできる見込み。残る論点は、git 管理外のフォルダーに指定したときの振る舞い。

## 実装の手がかり（2026-12-26 時点のコード）

- 受け口はある。`SidebarDisplayOverrides` は `showChangedFilesOnly` を持ち、`applied(to:)` も混ぜている。CLI 側の `CLIOpenOptions` と `CLIDisplayOverrides` に値が無いだけ
- 既存の窓に当てる経路は別にある。`ViewerDisplayOptionsApplier` と `SidebarDisplayState.applyCLIOverride` の両方に足さないと、開いている窓では黙って捨てられる（TASK-413 と同型）
- 絞り込みを入れるときは git の状態も要る。`--hidden-files` と同じ取り直しで足りるかを確かめる（`SidebarListingCoordinator` の `.toggleChangedFilesOnly`）
- 排他は `HiddenFilesFlag` と同じ `EnumerableFlag`。保存値は書き換えない
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 `befold --changed-only .` で、変更のあるファイルだけが並んだ窓が開く
- [ ] #2 すでに開いている窓に対しても効き、保存値（次に開く窓の設定）は変わらない。どちらもテストがある
- [ ] #3 git 管理外のフォルダーに指定したときの振る舞いを決め、テストで固定している
- [ ] #4 `--no-changed-only` との同時指定がパース段階で弾かれる
- [ ] #5 README の日英、配布サイトの CLI の説明、docs/dev/cli-launch.md と viewer-ui.md に載っている
- [ ] #6 着手前に /review-design を回し、結果を Implementation Plan に反映している
<!-- AC:END -->
