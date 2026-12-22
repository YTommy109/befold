---
id: TASK-939
title: 紹介サイトのトップページを、刺さる点だけを画像・動画中心で見せる構成に作り直す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-06T06:02:19Z'
updated_date: '2026-12-13T03:53:16Z'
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
- [x] #1 トップで強調する訴求点（少数）がユーザーと合意され、選んだ理由と外した点が Notes に記録されている
- [x] #2 各訴求点が画像または動画で示され、本文の文字量が作り直し前より減っている
- [x] #3 外した説明は詳細ページから辿れ、トップからの導線がある
- [x] #4 動画を置く場合、自動再生の可否・ファイルサイズ・prefers-reduced-motion での扱いが決まっている
- [x] #5 landing.tsx の『The only request befold makes is the update check.』を README と同じ事実（アップデートの確認とダウンロードの通信があり、サーバーが記録するが、ファイルの情報は含まない）へ直している（TASK-937 からの申し送り）
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. 素材: 短い動画を新しく撮る(ユーザーの端末で撮影)。題材は scripts/make-git-demo-repo.sh のリポジトリ。ツリー表示→⌃⌘G で変更ファイルだけに絞り込み(Sources/ と docs/ が自動で開く)→docs/design.md を選び、描画したままの差分を表示、の数秒。mp4(H.264・音声なし・幅 960)と、最後のコマのポスター画像を site/public/images/review-demo.* に置く
2. landing.tsx: Hero の見出しをレビューの訴求に替え、直下に動画を置く。読み手別の 3 節・機能カード・動作要件の節・インストールの節を消す。QuickLook の節は見出しの一文と動画だけ、カルーセルは残す。/features へのリンクと、過去バージョン(/releases)へのリンクを残す
3. 動きを減らす設定: quicklook-demo.js を、ページ内の自動再生動画をすべて止める形にし、demo-video.js に改名する
4. 使わなくなった FEATURES / MORE_FEATURES を shared.tsx から消し、file-types テストの参照を外す。site のテストを新しい構成に合わせる
5. 受け入れ条件 5: 誤った一文は安全の節ごと消える。トップに通信についての記述は残らない
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
訴求点の合意(2026-12-13): ユーザーが選んだのは 1 点。「サイドバーのツリー表示で変更ファイルだけに絞り込む機能と、レンダリング状態での差分表示でレビューが快適」。候補から外したもの: エージェント文書のライブリロード、QuickLook(Finder でスペースキー)、GitHub と同じ見た目と Mermaid。外した点と機能一覧は /features へ回す。
素材の現状: 既存の usecase-review-changed-only.png / screenshot-8.png は一覧表示(ツリーでない)、screenshot-12/13 はサイドバーを閉じた描画差分。ツリー×変更ファイルのみと描画差分が同じ画面に写った素材は無い。
AC#5: 誤った一文は landing.tsx の安全節(ja: アプリが出す通信は、アップデートの確認だけです / en: The only request befold makes is the update check.)の 2 か所だけ。/features と shared.tsx の FEATURES は README と同じ事実で書かれている。

素材(2026-12-13): レビューの動画を Claude がこのセッションで撮影した(screencapture -v で窓の範囲だけ、System Events と click-at でキー・クリックを送る)。題材は scripts/make-git-demo-repo.sh のリポジトリ、インストール版 befold 1.28.2、外観ダーク。流れ: ツリー表示で README を開いた状態 → ⌃⌘G で変更ファイルだけに絞り込み(Tests が消え、docs/ と Sources/ が自動で開く)→ docs/design.md を選ぶ → ⌘3 で描画したままの差分、の 11 秒。撮影後、外観(ライト)と ShowChangedFilesOnly(true)を元に戻し、撮影用の窓を閉じた。
動画の扱い(AC#4): autoplay・muted・loop・playsinline、preload=metadata。review-demo.mp4 は 960x600・30fps・H.264・音声なしで 71KB、ポスター(最後のコマ)は 137KB。QuickLook の動画(61KB)と同程度。prefers-reduced-motion のときは demo-video.js がページ内の自動再生動画をすべて止め、controls を付ける(ポスターに結果のコマが入っている)。
撮影で分かったこと: 新しい窓は保存値の ShowChangedFilesOnly を defaults write で false にしても、起動中のアプリでは true のまま開いた(窓の出発点はアプリが持っている値から取るため)。⌃⌘G で切ってからフォルダーを閉じて撮り始めた。

ユーザーの確認を受けた文言(2026-12-13): Hero 見出し「変更されたファイルだけを、レンダリング状態で読む。」/ 説明は差分の描画を主軸にし、GitHub のような変更ファイルへの絞り込みを付け足す形。QuickLook の節は「QuickLook 対応。」を頭に明記。カルーセルに見出し「多彩なビューア」(表記はサイトの「ビューア」に揃えた)。
文字量の実測(wrangler dev で <main> のタグと空白を除いた字数): ja 2757 → 362、en 4521 → 507。
外した説明の行き先: 機能一覧・安全性(通信の事実を含む)・インストール手順は /features にあり、トップ末尾の「すべての機能を見る」から辿れる。過去バージョンへのリンクも末尾に残した。「AI が書いた変更を読む」の記事はドラフトなのでリンクしていない。
現在仕様の文書(native-app-design.md など)への反映は不要(紹介サイトだけの変更で、アプリの構成は変わらない)。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
紹介サイトのトップページを、ユーザーと決めた訴求 1 点(変更ファイルだけに絞り込んだツリーと、描画したままの差分によるレビューの快適さ)に絞って作り直した。冒頭に新しく撮った 11 秒の動画(71KB)を置き、QuickLook の動画とカルーセルは見出しを付けて残し、読み手別の節・機能カード・動作要件とインストールの節を消して /features へ回した。本文の字数は ja 2757→362、en 4521→507。誤っていた通信の一文は消え、戻ったら落ちるテストを足した。
<!-- SECTION:FINAL_SUMMARY:END -->
