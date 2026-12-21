---
id: TASK-958
title: Markdown のレンダリング差分で、変更ブロック内の変わった語を強調する
status: Done
assignee:
  - '@claude'
created_date: '2026-12-21T06:04:42Z'
updated_date: '2026-12-21T14:40:18Z'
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
- [x] #1 同じ変更箇所の中で 1 対 1 に対応する削除ブロックと追加ブロック（同じ種類のブロック）について、描画後のテキストで変わった語だけが .diff-word で強調される
- [x] #2 強調範囲が <strong> / <em> / <a> / <code> などのインライン要素をまたいでも、要素の入れ子を壊さずテキストノードごとに包まれる（生成 HTML の構造をテストで確かめる）
- [x] #3 対応する相手が無いブロック（片側だけの追加・削除、段落の分割・結合など）と、両側とも全体が強調になる対には語の強調を出さない
- [x] #4 リンク先 URL だけ・書式だけ（文字は同じ）の変更では語の強調を出さず、ブロックの色分けは従来どおり残る
- [x] #5 見出しジャンプ・差分ジャンプ・検索・削除ブロックの id/name 除去の挙動が変わらない（既存テストが通る）
- [x] #6 docs/dev/viewer-ui.md のレンダリング差分の節に、語単位の強調の仕様と、出さない場合を追記する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. 対応付け（markdown-diff.ts）: orderDiffUnits が付ける変更箇所の番号（unit.block）ごとに、削除単位と追加単位を順に並べる。削除と追加の数が等しく、同じ位置どうしの開きトークンの種類（type と tag。例: paragraph_open/p、heading_open/h2、fence）が一致する対だけを対にする。数が違う変更箇所（段落の分割・結合、片側だけの追加・削除）は対にしない
2. 語の強調（markdown-diff.ts）: 対の両側を DOMParser で解析し、テキストノードを文書順に連結した文字列どうしを既存の wordDiffRanges で比べる。null（両側とも全体が強調、Intl.Segmenter が無い）なら何もしない。得た範囲を、テキストノードごとに分けて span.diff-word で包む（要素をまたがない）。削除側は同じ解析の上で id/name も外す（withoutAnchors と 1 回の解析にまとめる）
3. Mermaid の図（pre.mermaid）を含む対は強調しない。mermaid.run が要素の中身を図の元として読み直すため、span を差し込むと図が壊れる
4. 見た目は既存の .diff-add .diff-word / .diff-del .diff-word がそのまま効くので CSS は足さない
5. テスト（viewer-markdown-diff.test.ts）: 段落の 1 語の変更、インライン要素をまたぐ変更の入れ子、対にならない変更箇所、全体が変わる対、URL だけ・書式だけの変更、Mermaid、見出しの id 除去の維持。各テストが修正を戻すと落ちることを確かめる
6. docs/dev/viewer-ui.md のレンダリング差分の節に仕様を追記。設計スナップショットの「採らなかった案」は書き換えない（スナップショット層）

設計レビュー（/review-design、2026-12-21）: 実装方針を変える指摘なし。
- 1 判定の真実の源: 対にするかは変更箇所の番号と開きトークンの種類（構造）で決め、データの空きでは決めない。強調を出さない判定は wordDiffRanges の既存の null（全体が強調・分割器なし）をそのまま使う
- 2 不変条件: 削除側の id/name 除去は同じ解析の上で必ず行う（対にした削除ブロックでも外れることをテストで見る）
- 3 消費経路: .diff-word を探すのは diff-html.ts（ソース差分）だけで、レンダリング差分の DOM を選ぶセレクタは無い（rg で確認）。検索・見出しジャンプ・差分ジャンプは textContent と見出し要素・data-diff-block を見るので、テキストノードを span で包んでも変わらない。DOMPurify は既定設定なので span の class は残る。後から要素の中身を読み直すのは pre.mermaid（mermaid.run）なので除外する
- 4 新しい状態の表示: 新しい空状態は無い（強調が出ないときは従来の色分けのまま）
- 5 順序: 同期の文字列変換の中で完結し、描画の順序は変わらない
- 6 コスト: 対ごとに DOMParser 2 回と語分割 1 回。削除側は withoutAnchors の解析と 1 回にまとめるので、増えるのは追加側の 1 回。差分表示を組むときに 1 度だけ走る（段階読み込みの追記は差分中は止まっている）
- 7 測るもの: jsdom の DOMParser と Node の Intl.Segmenter で生成 HTML を測る。本番の WebKit と同じ API
- 8〜10: 非同期・粒度・Swift の型グループに当たらない（TS 1 ファイル内の変更）
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装: markdown-diff.ts に、変更箇所ごとの対応付け（pairChangedUnits）と、描画後テキストの語の強調（markChangedWords / markRanges）を足した。変更単位は切り離した文書の上で 1 回だけ解析し、削除側の id/name 除去と語の強調を同じ解析の上で行う。
計画からの差分: wordDiffRanges の「全体が強調」の判定だけでは、描画後のテキストに入るブロック末尾や要素の間の改行が共通部分として残り、全体が変わった段落・リストにも強調が付いた。強調の外に残るのが空白だけなら強調しない判定（coversAllVisible）を足した。テキストノードの列挙は TreeWalker を使わず子ノードの再帰にした（jest 環境に NodeFilter が無く、既存コードにも TreeWalker の使用例が無い）。
検証: 強調が出る側の 3 本は実装前に落ちることを確認。強調を出さない側の 5 つの条件（数の一致・種類の一致・全体の判定・Mermaid・削除側の id 除去）は、外すとそれぞれ対応するテストが落ちることを確認（種類のテストは最初は同じ文字列どうしで空振りしていたので、1 語違う形に直してから確認した）。jest 836 件・型検査・lint・整形が通過し、バンドルを再生成した。実機（Debug ビルド、WKWebView）で、見出し・段落・太字とリンクをまたぐ変更で語だけが強調され、全体が変わったリストには強調が付かないことを撮影して確認した。
文書: docs/dev/viewer-ui.md のレンダリング差分の節に追記した（yomiyasu の検査と照合を実行）。設計スナップショットの「採らなかった案」はスナップショット層なので書き換えていない。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Markdown のレンダリング差分で、対になる削除・追加ブロックの中の変わった語を .diff-word で強調するようにした。同じ変更箇所の削除と追加の数が等しく、同じ位置どうしが同じ種類のブロックのときだけ対にし、ソースではなく描画後のテキストを wordDiffRanges で比べて、テキストノードごとに包む（インライン要素をまたいでも入れ子は変わらない）。対にならない変更、全体が変わった対、リンク先・書式だけの変更、Mermaid の図を含む対には強調を出さない。各条件はテストで固定し、条件を外すと落ちることを確かめた。実機でも表示を確認した。
<!-- SECTION:FINAL_SUMMARY:END -->
