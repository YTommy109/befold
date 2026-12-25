---
id: TASK-967
title: Zenn に befold の使い方の記事を書いて公開する
status: To Do
assignee: []
created_date: '2026-12-25T14:21:12Z'
labels:
  - marketing
milestone: m-10
dependencies: []
references:
  - site/content/ai-code-review.ja.md
  - site/src/lib/referrer.ts
  - scripts/make-review-demo-repo.sh
  - TASK-964
priority: medium
type: task
ordinal: 915000
workflow_history:
  - at: '2026-12-25T14:21:14Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
動画（TASK-964）だけでは検索から見つけてもらいにくい。文字の記事のほうが検索に掛かりやすいので、Zenn（https://zenn.dev/）にアプリの使い方の記事を書く（2026-12-25 のユーザーの提案）。題材、本数、動画との順序は決まっていない。

配布サイトには、似た題材の記事が日英で 3 本ある（site/content の ai-code-review、finder-markdown-preview、medical-expenses）。同じ本文を転載すると検索で自分のサイトと競合するおそれがあるので、転載か書き下ろしかを先に決める。

題材の候補（Claude の案。ユーザーは未確認）: AI が書いた変更やプルリクを手元で読む使い方。TASK-964 の動画と同じ題材なので、デモ用リポジトリと画像を共用でき、記事から動画へも案内できる。

befold はブランチの変更を読むためのもので、コメントや承認は GitHub で行う。できないことをできるように書かない。実際の仕事のコードは載せない。Zenn の投稿は公開なので、公開の操作はユーザーが行うか、直前に承認を得る。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 題材と、サイトの既存記事との分け方（転載か書き下ろしか）をユーザーが決め、Notes に残している
- [ ] #2 宣伝を含む記事についての Zenn の規約・ガイドラインを確かめ、沿った内容になっている
- [ ] #3 記事に書いた機能の動作を、公開中の版の実機で確かめている
- [ ] #4 本文を yomiyasu で推敲し、ユーザーが公開前に読んで承認している
- [ ] #5 記事が Zenn で公開され、配布サイトへのリンクがある
- [ ] #6 記事のリンクから来たアクセスを、ほかの流入元と分けて数えられることを確かめている（`?ref=zenn` を想定）
<!-- AC:END -->
