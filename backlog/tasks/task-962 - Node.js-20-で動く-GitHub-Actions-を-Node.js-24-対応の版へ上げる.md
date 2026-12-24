---
id: TASK-962
title: Node.js 20 で動く GitHub Actions を Node.js 24 対応の版へ上げる
status: To Do
assignee: []
created_date: '2026-12-24T07:57:17Z'
labels: []
dependencies: []
references:
  - https://github.com/YTommy109/befold/actions/runs/51528782214
  - >-
    https://github.blog/changelog/2025-09-19-deprecation-of-node-20-on-github-actions-runners/
priority: low
type: chore
ordinal: 910000
workflow_history:
  - at: '2026-12-24T07:57:19Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
v1.29.1 の Release 実行（2026-12-24、run 51528782214）で、softprops/action-gh-release@v2 が廃止予定の Node.js 20 向けだという警告が出た。今は GitHub が Node.js 24 で強制的に動かしており、リリースは成功している。強制実行に頼った状態をやめる。

各 action の action.yml の runs.using を見た結果（2026-12-24）、node20 のものは次の 2 種類だけだった。
- .github/workflows/release.yml の softprops/action-gh-release@v2。v3 は node24。v3.0.0 のリリースノートに書かれた変更は、実行環境を Node 24 へ移すことが中心
- .github/workflows/ci.yml の actions/upload-artifact@v4（2 か所）。v5 も node20 で、node24 になるのは v6 から

checkout@v5 / setup-node@v5 / cache@v5 / setup-xcode@v1 は node24 なので対象外。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 release.yml と ci.yml が使う action の runs.using に node20 が残っていない
- [ ] #2 上げた版の変更点を確かめ、今の入力（files / prerelease、upload-artifact の各入力）がそのまま使えることを Notes に記録した
- [ ] #3 dev リリースの実行で DMG が添付され、既存のリリース本文が保たれ、Node.js 20 の警告が出ない
<!-- AC:END -->
