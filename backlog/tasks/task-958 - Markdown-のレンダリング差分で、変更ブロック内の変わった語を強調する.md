---
id: TASK-958
title: Markdown のレンダリング差分で、変更ブロック内の変わった語を強調する
status: To Do
assignee: []
created_date: '2026-12-21T06:04:42Z'
updated_date: '2026-12-21T06:40:27Z'
labels: []
dependencies: []
priority: low
type: feature
ordinal: 906000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Markdown のレンダリング差分（TASK-483、viewer-src/markdown-diff.ts）はトップレベルのブロック単位で削除色・追加色を付けるだけで、1 語だけ直した段落も書き換えた段落も同じ見た目になる。ソース差分には語単位の強調（.diff-word、TASK-528、viewer-src/diff-words.ts）があるが、レンダリング差分では「ソースの文字位置と描画後の DOM の対応がインライン記法で崩れる」として見送った（docs/superpowers/specs/2026-11-21-rendered-markdown-diff-design.md の「採らなかった案」）。2026-12-21 にユーザーから要望があった。
ソースの位置を DOM へ写すのではなく、対にした削除ブロックと追加ブロックの描画後のテキスト（テキストノードを連結したもの）どうしを既存の wordDiffRanges で比べ、範囲をテキストノードごとに包めば、上の見送り理由を避けられる見込み。削除ブロックと追加ブロックの対応付けは現状のコードに無いと見ているが、markdown-diff.ts / diff-units.ts の関数一覧を見ただけで未精査。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 同じ変更箇所の中で 1 対 1 に対応する削除ブロックと追加ブロック（同じ種類のブロック）について、描画後のテキストで変わった語だけが .diff-word で強調される
- [ ] #2 強調範囲が <strong> / <em> / <a> / <code> などのインライン要素をまたいでも、要素の入れ子を壊さずテキストノードごとに包まれる（生成 HTML の構造をテストで確かめる）
- [ ] #3 対応する相手が無いブロック（片側だけの追加・削除、段落の分割・結合など）と、両側とも全体が強調になる対には語の強調を出さない
- [ ] #4 リンク先 URL だけ・書式だけ（文字は同じ）の変更では語の強調を出さず、ブロックの色分けは従来どおり残る
- [ ] #5 見出しジャンプ・差分ジャンプ・検索・削除ブロックの id/name 除去の挙動が変わらない（既存テストが通る）
- [ ] #6 docs/dev/viewer-ui.md のレンダリング差分の節に、語単位の強調の仕様と、出さない場合を追記する
<!-- AC:END -->
