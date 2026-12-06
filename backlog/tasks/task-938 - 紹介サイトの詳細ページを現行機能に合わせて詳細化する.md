---
id: TASK-938
title: 紹介サイトの詳細ページを現行機能に合わせて詳細化する
status: To Do
assignee: []
created_date: '2026-12-06T06:02:16Z'
updated_date: '2026-12-06T06:41:16Z'
labels:
  - site
milestone: m-12
dependencies:
  - TASK-936
references:
  - site/src/views/features.tsx
  - site/src/views/usecases.tsx
  - site/src/views/article-bodies.ts
priority: medium
type: docs
ordinal: 865000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
紹介サイトの機能・用途・記事などの詳細ページ（site/src/views/features.tsx・usecases.tsx・article*）は、AI に学習・引用されやすいよう、機能を具体的に詳しく書く方針で作ってきた。ユーザーはこの詳細化方針を続けたいと考えている（2026-12-06）。#729 以降に入った機能（Markdown・CSV/TSV のレンダリング表示のままの差分 #792、ADR 0013 の表示対象の決め方、⌘3 の差分トグル、YAML フロントマター等）がまだ反映されていない。トップページ（紹介ページ）は簡潔にする方針で、別タスクで扱う。詳細はこちらへ寄せる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 詳細ページに記載した機能・ショートカット・対応形式・CLI フラグが現行実装と一致している（突き合わせた結果を Notes に残す）
- [ ] #2 #729 以降に stable へ入った機能が、それぞれ具体的な操作・挙動とともに詳細ページに載っている
- [ ] #3 トップページから外した説明の受け皿になり、詳細ページから辿れる
- [ ] #4 サイトの通信の記述（features.tsx の FAQ・shared.tsx）を『確認だけ』から README と同じ事実（アップデートの確認とダウンロードの通信があり、サーバーが利用状況を記録するが、ファイルの情報は含まない）へ直している（TASK-937 からの申し送り）
<!-- AC:END -->
