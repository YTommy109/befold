---
id: TASK-935
title: Markdown 先頭の YAML フロントマターが本文として描画される
status: Done
assignee:
  - '@claude'
created_date: '2026-12-05T13:43:46Z'
updated_date: '2026-12-06T04:12:17Z'
labels: []
dependencies: []
priority: medium
type: bug
ordinal: 862000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
先頭に YAML フロントマター（--- で挟んだ type/title/description/tags 等）を持つ .md をレンダリングビューで開くと、フロントマターが本文として描画される。1 行目の --- が水平線になり、2 行目以降が段落としてまとまり、閉じの --- がその段落を Setext 見出し（h2）にする。結果、メタ情報が太字の大きな 1 段落として本文の先頭に出る。GitHub・VS Code プレビュー・Obsidian などはフロントマターを本文として描画しないため、befold だけ見た目が崩れる。markdownlint は検査ツールで描画に影響しないので、設定変更では解消しない。2026-12-05 時点で、viewer-src と BefoldKit の Markdown 描画経路にフロントマターを扱う処理は無い（grep で確認。同梱 mermaid 内の処理は .mmd 用で .md には効かない）。表示方法（非表示 / GitHub 風の表 / 折りたたみ）は着手時に決める。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 ファイル先頭の --- から閉じの --- までのフロントマターが、本文の水平線・見出し・段落として描画されない
- [x] #2 閉じの --- が無い文書や、先頭以外の --- は従来どおり水平線や Setext 見出しとして描画される
- [x] #3 フロントマターを持つ文書でも、ソースビューの行番号・目次・スクロール位置の対応がずれない
- [x] #4 上記の判定と描画をテストで固定する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. markdown.ts に block ルール befold_front_matter を hr より前に登録する。絶対行 0・行頭が --- のみ(末尾空白可)で開き、同じ形の --- で閉じる。閉じが無ければ false を返して従来どおり hr/Setext に任せる(AC #2)
2. 出力は fence トークン(info 'yaml'、map は開きから閉じまで)にする。既存の fence 描画(hljs ハイライト)をそのまま使い、レンダリング差分(token.map で行を引き当てる)もフロントマターの変更を表示できる。表示方法は「YAML コードブロックとして表示」を選んだ(非表示は差分で中身の無い +/- 枠になり、表は新しい描画規則が要る)。未確認の製品判断としてユーザーに報告する
3. チャンク追記(appendMarkdownChunk)は各チャンクを単体で render するため、env に続きのチャンクであることを渡し、ルールはそのとき働かない。フロントマターが最初のチャンクの境界を越えるほど長い場合は閉じが無い扱いで hr に落ちる(shortcut コメントで明記)
4. AC #3: ソース表示は生テキストで描画が別経路、スクロール復元は scrollTop、見出しジャンプは描画 DOM の h1-h3 を見るだけで行対応を持たない。行対応を持つのはレンダリング差分の token.map のみで、ルールが絶対行で map を付けるため後続ブロックの map はずれない。テストで固定する
5. テスト: viewer-test にフロントマターの判定(先頭のみ・閉じ無し・続きチャンク・YAML 内の # 行)と差分の行対応を足す。viewer-bundle.js を再ビルド。file-type-display.md を更新
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
方針: markdown-it の block ルール befold_front_matter(table の前)で、絶対行 0・ルート・インデント無しの --- から同じ形の閉じ --- までを fence トークン(info 'yaml'、map は開き〜閉じ)として出す。表示方法は「YAML コードブロックとして表示」を選んだ。非表示だとレンダリング差分でフロントマターの変更が中身の無い +/- 枠になり、GitHub 風の表は新しい描画規則が要る。fence にすれば既存の hljs ハイライトと token.map による差分の引き当てがそのまま通る(単純化の検討結果)。段階読み込みの続きチャンクは文書先頭ではないため appendMarkdownChunk が env { continuation: true } を渡し、判定を切る。最初のチャンクを越える長さのフロントマターは閉じが無い扱いで水平線に落ちる(shortcut コメントで明記)。
AC #3 の根拠: ソース表示は生テキストを別経路で描き、スクロール復元は scrollTop、見出しジャンプは描画 DOM の h1-h3 を見るだけで行対応を持たない。行対応を持つのはレンダリング差分の token.map だけで、ルールが絶対行で map を付けるため後続ブロックの map はずれない(テストで固定)。
検証: viewer-test/viewer-markdown-front-matter.test.ts 7 件。ルール登録を外すと 3 件(コードブロック化・token.map・差分)、continuation を外すと続きチャンクの 1 件が落ちることを実測。jest 812 件・swift test --skip Integration --skip PDF 1927 件 + 79 件成功、oxlint/oxfmt/tsc 成功、viewer-bundle.js 再ビルド。Swift は触っていないため swiftformat / swiftlint ベースラインは対象外。render.ts は max-lines 400 ちょうどだったため、appendMarkdownChunk の既存コメントを 1 行詰めて収めた。
docs/dev/file-type-display.md の Mermaid・Markdown 節に追記。native-app-design.md は型・構成に変化が無いため更新不要。
未確認: 実機(WKWebView)での見た目、BOM 付き UTF-8 の先頭で判定が効くか(FileReading の BOM 除去に依存)。

ユーザー確認で表示方法を変更: コードブロック表示は本文のコードと見分けが付かないため、閉じた折りたたみ(<details class="front-matter"><summary>フロントマター</summary>…)の中の YAML コードブロックにした(ユーザーが 非表示 / GitHub 風の表 / 折りたたみ から選択)。fence トークンに token.meta で目印を付け、fence 描画で包む。見出しの文言は ViewerBridge.uiStringsScript の frontMatter(viewer.markdown.frontMatter、en/ja)で注入。閉じた折りたたみの中の検索一致が見えない問題は、moveFindHighlight で現在の一致を囲む閉じた <details> を開いて解消(本文に書かれた <details> にも効く)。再描画では閉じた状態に戻る(開閉状態は保持しない)。
検証: フロントマターのテスト 9 件。token.meta を外すと 3 件、details を開く処理を外すと検索の 1 件が落ちることを実測。jest 814 件、swift test --skip Integration --skip PDF 1927 + 79 件成功(ViewerBridgeContractTests の uiStrings キー数を 7→8 へ更新)、変更した Swift 2 ファイルの swiftlint 新規警告 0。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Markdown 先頭の YAML フロントマター(--- 〜 ---)を、水平線・段落・Setext 見出しではなく、閉じた折りたたみ「フロントマター」の中の YAML コードブロックとして描くようにした(表示方法はユーザーが選択)。markdown-it の block ルールで fence トークンとして出すため、ハイライトとレンダリング差分(フロントマターの変更も 1 ブロックとして色付け)が既存経路のまま働く。閉じの無い文書・先頭以外・インデント/引用内・段階読み込みの続きチャンクは従来どおり。検索の現在の一致が閉じた <details> の中にあれば開く。テスト 9 件で固定(修正を戻すと落ちることを実測)、jest 814 件・swift test 2006 件成功。
<!-- SECTION:FINAL_SUMMARY:END -->
