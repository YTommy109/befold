---
id: TASK-949
title: 読み込み結果の形と上限を「ホスト×種別」の表にまとめる
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T01:32:47Z'
updated_date: '2026-12-14T14:02:06Z'
labels:
  - refactor
  - design-audit
dependencies: []
documentation:
  - docs/dev/text-loading-dataflow.md
  - docs/adr/0009-render-pdf-with-pdfkit.md
priority: low
type: task
ordinal: 880000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-12 の設計監査で挙がった指摘。#812（`--check` が QuickLook の 2MB 上限を受け取る）の背景にある構造。

- `ViewerLoadPipeline.load(_:oneShotLoad:)` の `oneShotLoad` 1 つが、hash 計算の省略・文字コードの全量走査の短縮・QuickLook 用のサイズ上限の 3 つを兼ねている
- サイズ上限 5 つが `ContentLoader`（50MB / 10MB / 20MB / 2MB）と `NormalizedTextCache`（100MB）に分かれている
- `ViewerLoadPipeline.Outcome.full` 1 つで、テキスト・base64 化した画像・拒否理由付きの空 content を兼ねている
- 1 回の読み込みで `fileExists` → `isBinary` → `fileSize` → `readData` と何度もファイルを見に行く

#812 の修正は個別に行ってよい。このタスクは、同じ型のずれを構造で起きないようにするためのもの。PDF を Data で運ぶ方針は ADR 0009 の決定なので変えない。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 読み込みの振る舞い（上限・hash・走査量）がホストの種類（アプリ・QuickLook・--check）を表す 1 つの値から導かれ、Bool の兼用が無くなる
- [x] #2 サイズ上限がホストと種別の表として 1 か所にある
- [x] #3 読み込み結果の型が、見つからない・拒否・テキスト・バイナリを別の case として区別する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
## 旧挙動（変えない値。2026-12-14 にコードから書き出し）
| 読み込みの形 | アプリ | --check | QuickLook | 出どころ |
|---|---|---|---|---|
| バイナリ（画像・PDF） | 50MB | 50MB | 50MB | ContentLoader.maxFileSizeBytes |
| 行指向テキスト（チャンク） | 100MB | 100MB | 100MB | NormalizedTextCache.maxFileSizeBytes |
| 全量テキスト（mmd/svg/html ほか非チャンク） | 10MB | 10MB | 2MB | nonChunkableSizeLimit |
| XSLT に載る全量 XML | 20MB | 20MB | 2MB | fullLoadSizeLimit(.xml) |
hash: アプリだけ計算（--check は現在 oneShotLoad: false なので計算しているが、判定には使わない）。文字コードの全量走査の短縮: QuickLook だけ。

## 設計
1. BefoldCore に LoadHost（app / quickLook / check）を新設（LoadHost.swift）。
   - computesHash: app だけ true
   - encodingFallbackScanLimit: quickLook だけ TextEncoding.oneShotFallbackScanBytes、他は nil
   - sizeLimit(for: LoadShape) -> Int: LoadShape は binary / chunkedText / wholeText / xmlTransform。default 無しの網羅的 switch で、app と check は同じ case パターンで返す（#812 の再発を構造で防ぐ）。上限の実測コメントは表へ移す。
2. ViewerLoadPipeline.load(_:host:embedLocalImages:imageEmbedder:)。host は既定値なしの必須引数（oneShotLoad: Bool = false を置き換える）。ViewerLoadStarter は .app、OneShotRenderer は .quickLook、CLICheckCommand は .check。embedLocalImages は QuickLook が rendererFeatures から決めるので引数のまま残す。
3. NormalizedTextCache.init(data:normalizeFully:host:)。host は必須。100MB 判定は host.sizeLimit(for: .chunkedText) から読む。oneShotLoad を製品コードから 0 件にする。
4. ContentLoader を削除し、そのサイズ確認・読み出し・hash をパイプラインへ畳む。状態を持たない型で、DocumentSource も Inputs へ渡すためだけに保持していた。Inputs は fileReader だけを取る 1 つの init になり、「fileReader と contentLoader が別の FileReading を見る」組み合わせ自体が書けなくなる。hash の作り方は NormalizedTextCache と 1 つの関数に寄せる。MarkdownImageEmbedder.defaultMaxImageSizeBytes は表の binary 行から読む。
5. Outcome を分ける: missing / rejected(RejectReason) / chunked(session:cache:firstChunk:isAtEnd:) / text(String, cache:, hasDeclaredHTMLCharset:) / image(base64: String, contentHash: Int?) / pdf(Data, contentHash: Int?)。成功の case は拒否理由を持てず、拒否は content・hash・cache を持てない（「hash は成功時だけ non-nil」が構造になる）。画像の base64 化はパイプライン（MainActor の外）に残す。PDF は Data のまま（ADR 0009）。
6. 受け手 3 か所を写し直す: DisplayState.init(outcome:)、OneShotRenderer.render(from:)（image は従来の .full と同じく content を通す、pdf は従来どおり unsupportedFormat）、CLICheckCommand.rejectReason（rejected だけが理由を返す）。
7. テスト: 表の値を旧挙動と突き合わせる（全 LoadShape で check == app、quickLook の 2 行が 2MB）、上限ちょうど / +1 の挙動、--check を quickLook に写すと CLICheckCommandTests の 2MB+1 が落ちることを確かめる。同語反復の「fullLoadSizeLimit == 定数」は挙動のテストへ置き換える。ContentLoaderTests はパイプラインのテストへ移す。
8. 文書: text-loading-dataflow.md・native-app-design.md など、oneShotLoad / Outcome.full / max*SizeBytes / ContentLoader の引用を追随させる。

## 範囲外（Notes に理由を残しユーザーに確認）
Description 4 点目（fileExists → isBinary → fileSize → readData の多重アクセス）は AC に無い。読む前のサイズ確認を残す必要があり、setSize だけで超過を作るテストが十数件あるため、このタスクでは変えない。

## /review-design の結果（2026-12-14）
1. 判定の真実の源: 拒否を「空の content + 理由」から rejected(理由) の case へ移すので、中身の空で判定する余地が減る。該当なし。
2. 不変条件: 「hash は成功時だけ non-nil」と「存在確認と読み出しは同じ FileReading」がどちらも型で破れなくなる。PDF を Data で運ぶ ADR 0009 は変えない。
3. 消費経路: Outcome の受け手は DisplayState.init(outcome:)・OneShotRenderer.render(from:)・CLICheckCommand の 3 か所（rg で確認）。NormalizedTextCache を作る製品コードはパイプラインだけ。同じ役割の hash 関数 2 つ（ContentLoader / NormalizedTextCache）は 1 つにする。上限の兄弟参照は MarkdownImageEmbedder.defaultMaxImageSizeBytes を表へ寄せる。
4. 新しい表示: 新しい状態は増えない（rejected は従来の拒否バナーに写す）。該当なし。
5. ライフサイクル: 画像の base64 化は MainActor の外（パイプライン）に残す。削除する ContentLoader は状態を持たないので、DocumentSource で使い回していた順序依存は無い。
6. 高頻度経路: 読み込みはファイルを開く・再読込のたびで、処理量は変わらない。--check は hash を省くぶん軽くなる。
7. 測るもの: check の値を app と同じ case パターンで返す構造に加え、全 LoadShape で check == app を見るテストを置く。表の値の同語反復テストは上限ちょうど / +1 の挙動に置き換える。
8. 世代管理: 非同期の差し替えの扱いは変えない。該当なし。
9. 守らせるもの: host は load と NormalizedTextCache.init の必須引数（既定値なし）、上限は default 無しの網羅的 switch。どちらも破ればコンパイルエラー。
10. 型グループ（scripts/check-type-group-size.sh）: ViewerLoadPipeline 299 → 約 310（バイナリ読み込み +25、LoadedContent の組み立てと Inputs の 2 つ目の init の削除で -35 程度、Outcome の case 追加 +10）。DocumentSource 311 → 約 308。LoadHost 新設 約 80。ContentLoader 136 行は削除。プロトコル準拠・注入クロージャは増えず、Inputs の stored property が 1 つ減る。
挙動の差: --check が hash を計算しなくなる（判定には使っていないので外から見える差は無い）。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 実装（2026-12-14）
- LoadHost（app / quickLook / check）を新設し、hash の計算（computesHash）・文字コード判定の走査量（encodingFallbackScanLimit）・サイズ上限（sizeLimit(for: LoadShape)）をこの値から導く。上限は default 無しの網羅的 switch の表にだけ置き、app と check は同じ case パターンで返す。ViewerLoadPipeline.load と NormalizedTextCache.init は host を既定値なしの必須引数で受け取る。製品コードの oneShotLoad は 0 件。
- ContentLoader を削除し、そのサイズ確認・読み出し・hash をパイプラインの loadBinary へ畳んだ。Inputs は fileReader だけを受け取る 1 つの init になり、DocumentSource の contentLoader も消えた。hash の作り方は NormalizedTextCache.contentHash(of:) の 1 つにした。MarkdownImageEmbedder の画像上限は表の binary 行から読む。
- Outcome を missing / rejected / chunked / text / image / pdf に分けた。成功の case は拒否理由を持てず、拒否は内容・hash・キャッシュを持てない。画像の base64 化はパイプライン（MainActor の外）に残した。受け手 3 か所（DisplayState・OneShotRenderer・CLICheckCommand）を写し直した。QuickLook の image は従来の .full と同じく content を通し、pdf は従来どおり unsupportedFormat。
- 挙動の差: --check は hash を計算しなくなった（判定には使っていないので、外から見える差は無い）。

## 検証
- swift test: befoldTests 2106 件・befoldWebKitTests 8 件・befoldPDFTests 90 件・befoldCLITests 82 件、すべて通過。
- 変異テスト: CLICheckCommand の host を .quickLook に変えると、CLICheckCommandTests の「QuickLook の上限を超えても GUI の上限内のテキストは開けると判定される」だけが落ちた（戻して通過）。
- LoadHostTests: 表の 8 値が旧定数と一致すること、全 LoadShape で check == app（上限と走査量）、hash はアプリだけ・走査の短縮は QuickLook だけ、を見る。XML の上限テストは同語反復（fullLoadSizeLimit == 定数）をやめ、同じ 2MB 超の XML が本体では text、QuickLook では chunked になる挙動で書き直した。
- swiftlint: main とのベースライン差分で新規 0 件、ViewerLoadPipeline.load の function_body_length が 1 件解消。swiftformat --lint 0 件。markdownlint・check-doc-symbols・check-doc-citations・check-type-group-size はいずれも終了コード 0。
- xcodebuild: Swift のコンパイルは通り、BefoldCore.framework に LoadHost が入っていることを strings で確認した。.app 内に残っていた befoldTests.xctest が未署名で CodeSign が失敗したが、手元の Xcode 27.2 の環境の問題で今回の変更とは関係ない（CI は 26.6 に固定）。
- 文書: text-loading-dataflow.md・quicklook.md・file-type-display.md・viewer-rendering-dataflow.md・native-app-design.md・rules/product-code.md・ADR 0009 の決定の節・performance-reviewer エージェントを追随させた。

## 範囲外（ユーザーに確認する）
Description の 4 点目（1 回の読み込みで fileExists → isBinary → fileSize → readData と何度もファイルを見に行く）には AC が無く、このタスクでは変えていない。読んでから data.count で判定する形にまとめると読む前のサイズ確認が消え（100MB 超を読み込んでから拒否することになる）、setSize だけで超過を作っているテストが十数件ある。

## 検証の訂正・追加（同日）
- xcodebuild の記録を訂正する。先の CodeSign 失敗（終了コード 65）の原因は、.build/xcode の befold.app 内に残っていた befoldTests.xctest / befoldPDFTests.xctest（更新 11:04、今回の成果物は 22:46。stat で確認）が未署名だったこと。別の DerivedData（.tmp/task949/dd）で xcodebuild build -scheme befold を回し直し、終了コード 0 を確認した。
- 変異テストの追加: LoadHost.computesHash で .check も true にすると、ViewerLoadPipelineBinaryTests の「--check は画像の hash を計算しない」と LoadHostTests の「hash を計算するのはアプリだけ…」の 2 件が落ちた（戻して差分なし）。
- LoadHostTests の「表へ移す前の値と同じ」は残す。他の上限テストは表の値から境界を作るので、表の数字が変わっても通る。値の変化を検知できるのはこのテストだけ。

## 責務レビュー（responsibility-reviewer）の対応
- H1（.check で computesHash が true）: 誤検知。レビューが読んだのは変異テストで一時的に書き換えていた最中のファイルで、元の状態は case .app: true だった。
- M1（hash の「計算するか」と「どう作るか」が NormalizedTextCache と loadBinary の 2 か所に分かれている）: 対応した。LoadHost.contentHash(of:) -> Int? の 1 か所にまとめ、computesHash と NormalizedTextCache.contentHash(of:) は削除した。変異（.check も hash を返す）で LoadHostTests と ViewerLoadPipelineBinaryTests の 2 件が落ちることを確認した。4 ターゲットのテストは通過し、swiftlint の新規違反は 0 件。
- L1（MarkdownImageEmbedder が表の binary 行を流用している）: 対応しない。旧 ContentLoader.maxFileSizeBytes からの付け替えで、表示と同じ上限を意図して使っている。
- 質問 1・3（LoadHost の凝集と ViewerLoadPipeline の責務）: 指摘なし。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
読み込みの振る舞いを、ホストの種類を表す LoadHost（app / quickLook / check）1 つから導く形にした。oneShotLoad: Bool が兼ねていた hash の省略・文字コード走査の短縮・QuickLook 用の上限を分け、--check は上限と走査量をアプリと同じ case パターンから受け取る（#812 の再発を構造で防ぐ）。サイズ上限 5 つは LoadHost.sizeLimit(for: LoadShape) の網羅的な表 1 か所に集めた。Outcome は missing / rejected / chunked / text / image / pdf に分け、成功と拒否の不正な組み合わせを書けない形にした。状態を持たない ContentLoader はパイプラインへ畳んで削除した。テスト 4 ターゲット通過、変異テストで --check の上限の取り違えが落ちることを確認、swiftlint 新規 0 件。Description 4 点目（ファイルの多重アクセス）は AC 外として残し、扱いをユーザーに確認する。
<!-- SECTION:FINAL_SUMMARY:END -->
