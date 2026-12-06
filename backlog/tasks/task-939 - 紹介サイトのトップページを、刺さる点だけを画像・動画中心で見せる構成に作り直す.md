---
id: TASK-939
title: 紹介サイトのトップページを、刺さる点だけを画像・動画中心で見せる構成に作り直す
status: To Do
assignee: []
created_date: '2026-12-06T06:02:19Z'
updated_date: '2026-12-06T06:41:16Z'
labels:
  - site
milestone: m-12
dependencies: []
references:
  - site/src/views/landing.tsx
  - site/src/views/landing-screenshots.ts
  - site/public/quicklook-demo.js
priority: medium
type: feature
ordinal: 866000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
トップページ（site/src/views/landing.tsx）は機能を足すたびに説明が増え、文字が多い。ダウンロード数が伸びていない（2026-12-06 時点でユーザーの所感）。ユーザーの方針: (1) ユーザーに刺さる点を強調し、刺さらないことは書かないシンプルな構成にする (2) 文字より画像・動画で見せる。網羅的な機能説明は詳細ページ側（詳細化方針）が受け持つので、トップでは削ってよい。どの点が刺さるかは未確定で、着手時に候補を挙げてユーザーと決める。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 トップで強調する訴求点（少数）がユーザーと合意され、選んだ理由と外した点が Notes に記録されている
- [ ] #2 各訴求点が画像または動画で示され、本文の文字量が作り直し前より減っている
- [ ] #3 外した説明は詳細ページから辿れ、トップからの導線がある
- [ ] #4 動画を置く場合、自動再生の可否・ファイルサイズ・prefers-reduced-motion での扱いが決まっている
- [ ] #5 landing.tsx の『The only request befold makes is the update check.』を README と同じ事実（アップデートの確認とダウンロードの通信があり、サーバーが記録するが、ファイルの情報は含まない）へ直している（TASK-937 からの申し送り）
<!-- AC:END -->
