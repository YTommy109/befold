---
id: TASK-962
title: Node.js 20 で動く GitHub Actions を Node.js 24 対応の版へ上げる
status: Done
assignee: []
created_date: '2026-12-24T07:57:17Z'
updated_date: '2026-12-24T14:50:56Z'
field_updated_at:
  status: '2026-12-24T14:50:56.709Z'
  content: '2026-12-24T14:50:56.709Z'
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
  - at: '2026-12-24T12:52:13Z'
    from: To Do
    status: In Progress
  - at: '2026-12-24T12:52:23Z'
    checked: {ac: [1, 2]}
  - at: '2026-12-24T14:50:56Z'
    from: In Progress
    status: Done
    checked: {ac: [3]}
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
- [x] #1 release.yml と ci.yml が使う action の runs.using に node20 が残っていない
- [x] #2 上げた版の変更点を確かめ、今の入力（files / prerelease、upload-artifact の各入力）がそのまま使えることを Notes に記録した
- [x] #3 dev リリースの実行で DMG が添付され、既存のリリース本文が保たれ、Node.js 20 の警告が出ない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-24 softprops/action-gh-release を v2 → v3、actions/upload-artifact を v4 → v7 に上げた。使っている全 action の action.yml を見て、runs.using がすべて node24 であることを確認。actionlint の指摘 0 件。
変更点の確認（action.yml の差分とリリースノート）:
- action-gh-release v3: files / prerelease はそのまま使える。v3.1.0 から同名の別ファイルと、確認できないアップロードは失敗になる。DMG は 1 ファイルなので当たらない。body を渡していないため、先に作ったリリースの本文を保つ動作が要件（AC #3 で確かめる）。
- upload-artifact v7: name / path / if-no-files-found / retention-days はそのまま。v7 で増えた archive は既定 true で、これまでと同じ zip 保存。起票時は v6 と書いたが、同じ node24 の最新である v7 にした。
未確認: upload-artifact のステップは if: failure() なので、CI が落ちたときにしか動かない。
残り: マージ後に dev リリースを実行して AC #3 を確かめる。

dev リリース v1.29.2-dev.1（run 51601848232、2026-12-24）で確認した。DMG（8801663 バイト）が添付され、先に書いたリリース本文は先頭にそのまま残り、Node.js 20 の警告は出なかった。appcast-develop.xml は 1.29.2-dev.1、appcast.xml と配布サイトのダウンロードは 1.29.1 のまま。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
softprops/action-gh-release を v3 へ、actions/upload-artifact を v7 へ上げた（PR #856）。dev リリースで、DMG の添付、リリース本文の保持、Node.js 20 の警告が無いことを確かめた。upload-artifact は失敗時だけ動く手順で、ファイルを実際にアップロードするところは未確認。
<!-- SECTION:FINAL_SUMMARY:END -->
