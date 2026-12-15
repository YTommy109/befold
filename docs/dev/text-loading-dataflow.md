# テキスト読み込みデータフロー

<!-- constrained-by ./../../docs/superpowers/specs/2026-07-16-normalized-text-cache-design.md -->

本文書はファイルの読み込みから表示状態の更新までのデータフローを記録する。
読み込みの入口は `ViewerLoadPipeline.load(...)`（`BefoldApp/BefoldCore/ViewerLoadPipeline.swift`）で、
テキストは `NormalizedTextCache` と `StringChunkReader` で読む。
移行前の流れ（ファイルを 1MB ずつ読むチャンク読み込み）との比較は、
[設計スナップショット](../superpowers/specs/2026-07-16-normalized-text-cache-design.md)にある。

## 用語

| 用語 | 意味 |
|------|------|
| 行・ブロック指向 | `FileType.isChunkable` が true の種別（csv / tsv / code / markdown / xml）。ファイル全体を読み込んだうえで先頭チャンクだけを描き、残りは追記する |
| 非行指向 | mermaid / svg / html。全量を一括で読み込む |
| バイナリ | image / pdf。image は base64 化して `content` へ載せる。pdf は `Data` のまま運び、`PDFView` で描く |

## 全体図

```text
ViewerLoadPipeline.load(inputs, host:)
  ├─ ファイル不在 → .missing
  ├─ image / pdf → loadBinary()
  │         サイズチェック(50MB) → Data読込
  │         ├─ image → base64エンコード → .image(base64:, contentHash:)
  │         └─ pdf → PDF として開けるか確認 → .pdf(data, contentHash:)
  │                                    ※開けなければ .rejected(damagedDocument)
  ├─ isBinary判定(先頭の NUL バイト検出) → .rejected(binaryContent)
  ├─ サイズチェック(isChunkable なら 100MB、それ以外は 10MB。QuickLook は 2MB)
  │    └─ 超過 → .rejected(fileTooLarge)
  ├─ readData() でファイル全体を読み込む
  ├─ チャンク対象 (isChunkable)
  │    └─ loadChunked()
  │         NormalizedTextCache(data:, normalizeFully: false)
  │         → StringChunkReader(cache, ChunkBoundary(fileType:))
  │         → readNextChunk()
  │         ├─ XSL を解決できる xml → loadWhole() へ切り替え（needsWholeDocument）
  │         └─ → .chunked(session, cache, firstChunk, isAtEnd)
  ├─ 非チャンク対象テキスト (mermaid/svg/html)
  │    └─ loadWhole()
  │         NormalizedTextCache(data:, host:) で全量を正規化
  │         ├─ cache.text.utf8.count > 上限 → .rejected(fileTooLarge)
  │         └─ → .text(cache.text, cache:, hasDeclaredHTMLCharset:)
  └─ デコード失敗 → .rejected(unsupportedFormat)
```

読み込みの結果 `ViewerLoadPipeline.Outcome` は、見つからない（`.missing`）・拒否（`.rejected`）・
テキスト（`.chunked` / `.text`）・バイナリ（`.image` / `.pdf`）を別の case に分ける。
成功の case は拒否理由を持てず、拒否の case は内容・hash・キャッシュを持てない。
このため「hash は読み込みに成功したときだけ付く」という規則は、型で守られる。

`host`（`LoadHost`）は読み込みを行うホストで、アプリ（`.app`）・QuickLook（`.quickLook`）・
`befold --check`（`.check`）の 3 つがある。サイズ上限・hash の計算・文字コード判定の走査量は、
どれもこの値から決まる。`--check` は「GUI で開けるか」を予測するので、上限と走査量はアプリと同じにし、
判定に使わない hash だけを省く。

## NormalizedTextCache

`init(data:normalizeFully:host:)` は次の順で処理する。

- 行指向テキストの上限（100MB）を超えたら `fileTooLarge` を投げる
- 同一内容スキップ用の `dataHash`（SHA256）を計算する。アプリ以外のホストでは省く
- 文字コード判定のフォールバックは、QuickLook では先頭 1MB（`TextEncoding.oneShotFallbackScanBytes`）だけを走査する
- `TextEncoding.detectAndDecodeText` でエンコーディングを判定し、BOM を除いて 1 回だけデコードする
- CRLF / CR を LF に正規化し、行頭の位置を記録する

`normalizeFully: false`（チャンク読み込み）では正規化と行分割を init で済ませない。
`StringChunkReader` が `ensureNormalized` で、1 チャンク分の範囲だけを順に正規化させる。
100MB 級のファイルでも、ファイル全体を一度に正規化しないためである。
デコードした後は文字列として切り出すため、UTF-16 / UTF-32 / Shift_JIS / EUC-JP もチャンク読み込みできる。

## StringChunkReader

`readNextChunk()` は、`linesPerChunk`（1000 行）と `defaultMaxChunkBytes`（1MB）の
どちらか早い方でチャンクを切る。1MB で切った場合は行の途中で終わるため、次回はその位置から再開する。
区切ってよい位置は `ChunkBoundary(fileType:)` が種別ごとに決める。

| `ChunkBoundary` | 種別 | 区切る位置 |
|---|---|---|
| `.lines` | code / xml | 行境界 |
| `.csvQuotes` | csv / tsv | 行境界。ただしクォート内の改行では区切らない |
| `.markdownBlocks` | markdown | コードフェンスの外にある空行（Issue #307） |

## 検索フロー

```text
Cmd+F → _mmdToggleBarMode("search") → _mmdOpenFind()
  └─ runFind()
       表示済みの DOM だけを検索する
       段階読み込みの途中なら、件数表示に「表示範囲内」を付ける
```

検索のために残りのチャンクを読み込むことはしない。大きなファイルでも検索で固まらない。

## 表示状態の更新

```text
DocumentSource.apply(outcome)
  ├─ ViewerContentState.finishLoading(url:)   ※別のファイルへ移ったら contentHash を捨てる
  ├─ ViewerContentState.DisplayState(outcome:fileType:)
  │    ├─ .missing → nil → scheduleFileGone()
  │    ├─ .chunked → content = firstChunk, isTruncated = !isAtEnd, contentHash = cache.dataHash
  │    ├─ .binary  → data = PDF の Data, content = ""
  │    └─ .full    → content = loaded.content, isTruncated = false
  └─ ViewerContentState.applyDisplayState(state)
       ├─ 同じファイルの同一内容(dataHash・fileType が一致) → false を返して何もしない
       └─ 表示状態を一括で書き換え、contentRevision += 1 → onContentReloaded
```

dataHash を比べて同一内容をスキップするので、ファイルを再保存するたびに再描画することはない
（TASK-23）。スキップするのは同じファイルを読み直したときだけで、別のファイルへ移った時点で
contentHash を捨てる（`ViewerContentState.finishLoading(url:)`）。内容の同じ別ファイルへ
切り替えても、本文着地の通知（`onContentReloaded`）は出る（TASK-943）。

## サイズ制限

上限は `LoadHost.sizeLimit(for:)`（`BefoldApp/BefoldCore/LoadHost.swift`）の表にだけ置く。
行は読み込みの形（`LoadShape`）で、ファイル種別ではない。同じ xml でも、XSL の有無で
行指向と変換表示のどちらで読むかが変わるためである。

| 読み込みの形（`LoadShape`） | 対象 | アプリ・`--check` | QuickLook |
|------------|------|------|------|
| `binary` | image / pdf | 50MB | 50MB |
| `chunkedText` | csv / tsv / code / markdown / xml | 100MB | 100MB |
| `wholeText` | mermaid / svg / html | 10MB | 2MB |
| `xmlTransform` | XSL を解決できる xml（全量読み込みへ切り替え） | 20MB | 2MB |

`xmlTransform` の上限を超える xml は全量読み込みへ切り替えずにチャンク読み込みのまま描く。

## エンコーディング対応

デコードは `NormalizedTextCache` の init で 1 回だけ行い、以降は正規化済みのテキストを切り出すだけである。
次のエンコーディングに対応し、どれもチャンク読み込みできる。

- UTF-8（BOM の有無を問わない）
- UTF-16 / UTF-32（LE・BE、BOM 付き）
- UTF-16（BOM なし。NUL の位置から endian を推定する）
- Shift_JIS / EUC-JP などのレガシーエンコーディング（`NSString.stringEncoding(for:...)` で推定する。
  推定できなければ `unsupportedFormat` で拒否する）
