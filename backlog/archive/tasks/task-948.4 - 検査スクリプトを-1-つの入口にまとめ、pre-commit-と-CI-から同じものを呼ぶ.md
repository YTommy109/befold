---
id: TASK-948.4
title: 検査スクリプトを 1 つの入口にまとめ、pre-commit と CI から同じものを呼ぶ
status: Done
assignee: []
created_date: '2026-12-12T01:32:29Z'
updated_date: '2026-12-14T02:52:33Z'
labels:
  - ci
  - design-audit
dependencies: []
parent_task_id: TASK-948
priority: low
type: chore
ordinal: 879000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
検査スクリプトが 16 本あり、pre-commit（`scripts/setup-git-hooks.sh`）が 12 本を直列に呼ぶ。`check-doc-symbols`、`check-doc-citations`、`check-task-id-uniqueness`、`check-analytics-query-guard` は CI で走らないため、手元のフックを通らないコミットは素通りする。CI の対象パスの一覧が `on.push.paths`・`on.pull_request.paths`・`changes` ジョブの正規表現の 3 か所に重複し、同期をコメントに頼っている。一度きりの掃除スクリプト `clean-test-defaults.sh` も残っている（2026-12-12 時点）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 pre-commit と CI が同じ 1 つの入口（scripts/checks.sh）から、ソースを読むだけの検査一式（各検査の self-test を含む）を実行する。ツールチェーンの要る整形・lint（SwiftFormat・Oxlint/Oxfmt）は、CI の各ジョブと pre-commit が同じコマンドを呼ぶ
- [x] #2 CI の対象パスの定義が 1 か所にある
- [x] #3 役目を終えた一度きりのスクリプトが削除されている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
前提（実測・コード参照）
- pre-commit は setup-git-hooks.sh が書き出したフック（スクリプトを 1 本ずつ列挙）で、CI は ci.yml の type-group-size ジョブが別の一覧を持つ。doc-symbols / doc-citations / task-id-uniqueness / analytics-query-guard / optional-existential は CI に無い
- ci.yml の対象パスは on.push.paths・on.pull_request.paths・changes ジョブの正規表現の 3 か所
- インストール済みのフックは共有の .git/hooks（worktree の外）にあり、この作業からは書き換えられない
- main のブランチ保護に必須のステータスチェックは無い（gh api .../branches/main/protection で確認）。ジョブを消しても PR は止まらない

方針
1. scripts/checks.sh: ソースを読むだけの検査を self-test → 本番の順に回す 1 本の入口。どの一覧にも無い scripts/check-*.sh があれば落とす
2. scripts/pre-commit.sh: フックの中身。block-main-commits → swiftformat-lint → oxc-lint → checks.sh → warn-type-group-growth。setup-git-hooks.sh はこれを呼ぶフックだけを書く（以後、中身を変えても再実行は要らない）
3. .github/workflows/checks.yml（新規、パスで絞らない、ubuntu）: checks.sh と型グループの --check。ci.yml の type-group-size ジョブは削除
4. ci.yml: on.paths をやめ、changes ジョブの APP_PATHS 1 か所で判定する。PR の初回は PR の変更ファイル、追加の push はその push の差分（fast-forward のときだけ）、main への push は差分。取れなければ走らせる側へ倒す。TSan は main への push では changes に従う
5. clean-test-defaults.sh を削除。check-analytics-query-guard.sh は旧フックが名指しで呼ぶため、各クローンで setup-git-hooks.sh を再実行するまで残す

/review-design（実装と並行で回した。着手前に回すべきところを後追いにした）
- 項目1: 判定は変更ファイルという事実で、取得失敗・force-push・300 件超はすべて走らせる側
- 項目3: on.paths に依存していた記述（site.yml のコメント、/pr の手順）を直した。thread-sanitizer は on.paths で main push を絞っていたので changes に繋いだ
- 項目5: pre-commit に self-test が加わり、手元の実測で checks.sh 全体 13 秒（うち以前から走っていた doc-citations が 4 秒）
- 項目7: ubuntu で動くかは CI でしか確かめられない。mktemp -t prefix は GNU で落ちるので移植できる形にした
- 項目9: checks.sh が一覧に無い check-*.sh を落とす。テストターゲットと CI の対応は PackageProjectTargetParityTests（948.3）
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装と実測（2026-12-14）
- scripts/checks.sh: 9 検査（self-test → 本番）と 5 本の self-test。どの一覧にも無い check-*.sh があれば落とす（scripts/check-zzz-probe.sh を一時に置くと exit 1 で名指しされることを確認）
- scripts/pre-commit.sh を新設し、setup-git-hooks.sh はそれを呼ぶフックだけを書く。手元で pre-commit.sh 全体 21 秒（checks.sh 13 秒、うち doc-citations 4 秒は以前から pre-commit にあった。新たに増えたのは self-test のぶん約 6 秒）
- checks.yml を新設（パスで絞らない、ubuntu、ripgrep を入れる）。ci.yml の type-group-size ジョブを削除し、型グループの --check は checks.yml へ移した
- ci.yml: on.paths を削除し、changes ジョブの APP_PATHS 1 か所で判定。対象から scripts/check-*.sh・worktree-*・backlog-hygiene を外した（checks.yml が常に回す）。偽の gh で 11 通りを模擬（PR 初回のアプリ／文書のみ、追加 push の fast-forward／force-push、取得失敗、main への push の各種、.oxlintrc.json）してすべて期待どおり。thread-sanitizer は main への push では changes に従う
- 1 回目の実装で run_all を $(...) の中から呼んでおり、取得失敗時に exit がサブシェルだけを抜けて app=false になりうる形だった。模擬の前に読み直して直した
- ubuntu で落ちる箇所: check-doc-symbols / check-doc-citations の mktemp -t prefix（GNU は X が要る）を移植できる形にした。ほかに BSD 専用の書き方は grep で 0 件。ubuntu での実行そのものは PR の CI で確かめる（手元に Docker が無い）
- clean-test-defaults.sh を削除（参照 0 件）
- check-analytics-query-guard.sh は残した。インストール済みの旧フック（共有の .git/hooks、worktree の外）が名指しで呼ぶため、消すと各クローンでフックを入れ直すまでコミットが通らない。入れ直した後に消す旨をファイルに書いた
- 文書: docs/dev/development.md のフック表、native-app-design.md の担保の記述、site.yml のコメント、/pr の手順の on.paths の記述を更新。yomiyasu の run と verify を通した
- responsibility-reviewer は起動しない（Swift の型に触れていない）

追加の確認（コミット後）
- フックから呼ばれたときに git が渡す GIT_DIR / GIT_INDEX_FILE などを checks.sh の先頭で unset する。self-test が作る一時リポジトリへの操作が本物に触れないため。GIT_INDEX_FILE を index の写しに、GIT_DIR を実リポジトリに向けて pre-commit.sh を回し、status・branch・stash・HEAD が前後で変わらないことを確認した
- HOME を空にし、GIT_CONFIG_GLOBAL=/dev/null、GIT_CONFIG_NOSYSTEM=1 にして checks.sh を回し、exit 0。self-test はコミットする前に GIT_AUTHOR_* を自分で設定し、gh は偽物に差し替えている。ubuntu での実際の実行はまだで、PR の CI で確かめる
- 外した対象パス（check-*.sh・worktree-*・branch-completion・type-group-exceptions）を使う macOS のジョブは無い（ci.yml の scripts/ の参照は test-watchdog.sh だけ）。PackageProjectTargetParityTests は 2 件とも通った
- setup-git-hooks.sh が書くフックは、呼ぶスクリプトが無いブランチでは警告して終了 0 で抜ける。フックは全 worktree で共有されるので、入れ直した後に pre-commit.sh の無い古いブランチでコミットが止まらないようにした
- 利用者がすること: メインのクローンで scripts/setup-git-hooks.sh を実行し直す。それまでは旧フックが動く。実行し直したら check-analytics-query-guard.sh を消せる

2026-12-14 利用者がメインのクローンで setup-git-hooks.sh を実行し直し、フックが scripts/pre-commit.sh を呼ぶ形に替わった。互換のために残していた check-analytics-query-guard.sh を削除した（analytics-query.sh --self-test は checks.sh から直接呼んでいる）
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ソースを読むだけの検査を scripts/checks.sh の 1 本にまとめ、pre-commit（scripts/pre-commit.sh）と CI（新設の checks.yml、パスで絞らない）の両方がそれを呼ぶようにした。これまで CI に無かった doc-symbols / doc-citations / task-id-uniqueness / analytics-query のガード / optional-existential も CI で走る。ci.yml の対象パスは on.paths をやめて changes ジョブの 1 か所にした。一度きりの clean-test-defaults.sh を削除した。旧フックの互換のため check-analytics-query-guard.sh だけは、各クローンで setup-git-hooks.sh を実行し直すまで残す。
<!-- SECTION:FINAL_SUMMARY:END -->
