---
id: TASK-938
title: 紹介サイトの詳細ページを現行機能に合わせて詳細化する
status: Done
assignee:
  - '@claude'
created_date: '2026-12-06T06:02:16Z'
updated_date: '2026-12-06T07:03:18Z'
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
- [x] #1 詳細ページに記載した機能・ショートカット・対応形式・CLI フラグが現行実装と一致している（突き合わせた結果を Notes に残す）
- [x] #2 #729 以降に stable へ入った機能が、それぞれ具体的な操作・挙動とともに詳細ページに載っている
- [x] #3 トップページから外した説明の受け皿になり、詳細ページから辿れる
- [x] #4 サイトの通信の記述（features.tsx の FAQ・shared.tsx）を『確認だけ』から README と同じ事実（アップデートの確認とダウンロードの通信があり、サーバーが利用状況を記録するが、ファイルの情報は含まない）へ直している（TASK-937 からの申し送り）
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. CHANGELOG v1.24.0〜v1.27.2 の新機能・変更を詳細ページの記述と突き合わせ、欠けを洗い出す
2. /features だけが描画する分類済みの機能説明 FEATURE_SECTIONS（site/src/views/feature-sections.ts）を作り、操作・挙動まで書く。トップ共有の FEATURES / MORE_FEATURES は事実の訂正だけにとどめる
3. 実装と食い違う記述（⌘W、スライド窓、CLI の複数パス、通信の記述）を直す
4. 対応ファイルタイプ表の note に Markdown のフロントマター・レンダリング差分、CSV の列幅・差分、PDF の検索・ページ移動を足す
5. トップから外す可能性のある説明（約 200 ミリ秒のライブリロード、GitHub と同じ見た目、安全性、インストール手順）を /features に置く
6. file-types.test.ts の拡張子検査を FEATURE_SECTIONS まで広げ、vitest・lint・format・tsc を回す
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## AC1 実装との突き合わせ（2026-12-06）

| 記述 | 裏付け | 結果 |
|---|---|---|
| ショートカット全件（表と本文） | test/shortcuts.test.ts（MainMenuBuilder*.swift・ModeSegments を読んで /features の描画結果と突き合わせ） | 通過。⌘W は menu.file.close（performClose）で、タブがあればタブだけを閉じるため「タブ（最後の 1 つならウィンドウ）を閉じる」へ訂正 |
| 拡張子・サイズ上限 | test/file-types.test.ts（FILE_TYPE_GROUPS と BefoldKit、本文の .xxx は FEATURE_SECTIONS まで対象を広げた） | 通過 |
| CLI フラグ | BefoldCLI/OpenCLIOptions.swift・BefoldCLICommand.swift・BefoldKit/CLIOpenOptions.swift（--compare の値 parent-branch / default-branch / head）、docs/dev/cli-launch.md（終了コード 0/1/64、openPaths は個別ウィンドウ） | FAQ の『複数のパスをまとめて開く』を『それぞれのウィンドウで開く』へ訂正。CLI の機械的な検査は無い（手で照合） |
| スライド窓 | SlideKeyAction.swift（次・前の『ファイル』、Backspace も前）、SidebarContextMenu.openElsewhereEntries（フォルダー以外の全ファイル行） | 『HTML ファイル』『次のスライド』を訂正 |
| 文書内ジャンプの言語 | viewer-src/jump-function-provider.ts の FUNCTION_JUMP_LANGUAGES / DEFINITION_PATTERNS | 8 言語で一致 |
| UI 文言（フロントマター・続きを読み込む・スライドモードで開く・コマンドラインツールをインストール） | Localizable.xcstrings | 一致 |
| 通信の記述 | README.md / README.ja.md の Safe to open 節 | features.tsx の FAQ・FEATURE_SECTIONS・shared.tsx の MORE_FEATURES を同じ事実へ。landing.tsx の一文は TASK-939 AC5 の担当なので触っていない |

## AC2 #729 以降に stable へ入った機能（CHANGELOG v1.24.0〜v1.27.2）
フォルダー一覧の項目数と各行のメタデータ（#737）と ADR 0013 の開き方（#796）→『フォルダー一覧』。CLI の --diff/--compare/--line/--new-window（#736）→『ターミナルから』。PDF の /Rotate（#743）→『PDF』。検索ハイライトの統一（#745）→『ページ内検索』。⌘T・⌘W・空タブの置き換え・タブバー既定非表示（#750 ほか）→『ブラウザーと同じ感覚のタブ』。複数ファイルのドロップ→『複数ファイルのドロップ』。幅の広い CSV/TSV（#748、#752〜#757）→『CSV / TSV の表』。サイドバー表示のウィンドウ単位化（#764）→『サイドバー』。レンダリング差分と ⌘3 の独立トグル（#792）→『差分のオン・オフ』『レンダリングしたままの差分』。YAML フロントマター（#803）→『Markdown』。--hidden-files のパス必須（#805）は v1.27.3 タグに含まれ、『パスと一緒に』の書き方で矛盾しない。

## AC3 トップの説明の受け皿
landing.tsx が FEATURES / MORE_FEATURES 以外に持つ説明（GitHub と同じ見た目・Mermaid のコードブロック・約 0.2 秒の反映・安全性・QuickLook・インストール手順）は、すべて /features の FEATURE_SECTIONS と InstallSteps に置いた。トップのナビから /features へ辿れる。FEATURES / MORE_FEATURES のうち Quick Open・git を知っているリンク解決・最近使ったリポジトリ・スライド窓は FEATURE_SECTIONS が配列から直接取り込み、残りは同じ内容をより具体的に書き直した。TASK-939 でトップから FEATURES を外しても /features は痩せない（/features はもう FEATURES 全体を描画していない）。

## 見送り
記事（site/content）の ai-code-review は『比較の起点はデフォルトブランチとの分岐点』と書いており、比較基準の切り替え（v1.24.0）以降は既定の場合の説明になる。事例として誤りではないので触っていない。

## 追補（advisor レビュー後）
- 共有の機能説明の取り込みを filter から pick() に変え、見出しが見つからなければモジュール読み込み時に throw する（TASK-939 で FEATURES / MORE_FEATURES を削っても /features から黙って消えない。消せば Worker が起動せずテストが全滅する）
- 『大きなファイル』から XML を外した（FILE_TYPE_GROUPS の XML は chunkable: false・上限 nonChunkableText。README の Progressive rendering 節は XML を含めているが、表とテストが正）。FAQ のサイズ上限も XML を『一度に組み立てる』側へ足した
- FAQ の『上の「ターミナルから」の項目』を削除（JSON-LD に載る文面に位置の指示を残さない）
- 記事の突き合わせ: ai-code-review は『比較の起点はデフォルトブランチとの分岐点』『差分では削除行と追加行が並ぶ』を、既定の親ブランチ（GitComparisonTarget.windowDefault = .parentBranch）と ⌘3・レンダリング差分に合わせて日英とも直した。finder-markdown-preview の QuickLook のテキスト上限 2MB は ContentLoader.maxOneShotTextFileSizeBytes と一致。medical-expenses は機能の具体的な操作を書いておらず、食い違いなし
- 見た目: wrangler dev で /features と /en/features を開いて確認。分類見出し（.feature-defs-heading）とインストール手順（ol.install）の CSS を style.css に足した。日本語の導入文の改行由来の空白を除いた
- native-app-design.md など設計文書の更新は不要: 変更はサイトの文面と表示だけで、アプリの仕様は変えていない

## 訂正: XML の分割読み込み（2026-12-06、TASK-937 の README との突き合わせで判明）
上の追補の『大きなファイルから XML を外した（表とテストが正）』は誤り。BefoldKit/FileType.swift の isChunkable は .xml を true にしており、README の Progressive rendering 節が正しかった。誤っていたのはサイトの表（FILE_TYPE_GROUPS の XML が chunkable: false・上限 10MB）。表の chunkable を実装と照らすテストが無かったので、表の誤りが残っていた。
- XML を chunkable: true・上限 100MB に直した。XSLT で変換して表示する上限 20MB は SIZE_LIMITS_MB.xmlTransform として ContentLoader.maxXMLTransformSizeBytes と照合する（docs/dev/file-type-display.md『全量読み込みとサイズ上限』）
- 『大きなファイル』・FAQ のサイズ上限・ソースコードと XML の説明を直した
- test/file-types.test.ts に『表の分割読み込みの可否が FileType.isChunkable と一致する』を足した。XML を false に戻すと落ち、直すと通ることを確かめた

範囲の確認（2026-12-06）: ユーザーによると『詳細ページ』は /features（https://befold.degino.com/features）を指す。記事 ai-code-review の事実の訂正は範囲外だが、ユーザーの判断でこのコミットに残す。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
詳細ページ（/features）の機能説明を、トップと共有する FEATURES / MORE_FEATURES の列挙から、/features だけが描画する分類済みの FEATURE_SECTIONS（読む / git の差分 / ファイルを行き来する / ウィンドウとタブ / Finder とターミナルから / 安全に読める）へ置き換えた。v1.24.0〜v1.27.2 の機能を、操作と挙動まで書いている。⌘W・スライド窓・CLI の複数パス・記事 ai-code-review の比較の起点の誤記を直し、通信の記述を README と同じ事実（アップデートの確認とダウンロードの通信があり、サーバーが記録するが、ファイルの情報は含まない）へ揃えた。インストール手順も /features に置いた。検証: site で vitest 438 件が通過した（ショートカットと拡張子の突き合わせを含み、拡張子検査は FEATURE_SECTIONS まで広げた）。lint・format・tsc・markdownlint も通過。wrangler dev で日英の /features の表示を確認した。landing.tsx の『アップデートの確認だけ』は TASK-939 の担当なので変えていない。
<!-- SECTION:FINAL_SUMMARY:END -->
