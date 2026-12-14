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
ViewerLoadPipeline.load(inputs)
  ├─ ファイル不在 → .missing
  ├─ pdf → ContentLoader.loadData()
  │         サイズチェック(50MB) → Data読込 → PDF として開けるか確認
  │         → .binary(data)              ※開けなければ damagedDocument で拒否
  ├─ image → ContentLoader.load()
  │         サイズチェック(50MB) → Data読込 → base64エンコード
  │         → .full(base64, cache: nil)
  ├─ isBinary判定(先頭の NUL バイト検出) → .full(binaryContent, cache: nil)
  ├─ サイズチェック(isChunkable なら 100MB、それ以外は 10MB。QuickLook は 2MB)
  │    └─ 超過 → .full(fileTooLarge, cache: nil)
  ├─ readData() でファイル全体を読み込む
  ├─ チャンク対象 (isChunkable)
  │    └─ loadChunked()
  │         NormalizedTextCache(data:, normalizeFully: false)
  │         → StringChunkReader(cache, ChunkBoundary(fileType:))
  │         → readNextChunk()
  │         ├─ XSL を解決できる xml → loadFull() へ切り替え（needsWholeDocument）
  │         └─ → .chunked(session, cache, firstChunk, isAtEnd)
  ├─ 非チャンク対象テキスト (mermaid/svg/html)
  │    └─ loadFull()
  │         NormalizedTextCache(data:) で全量を正規化
  │         ├─ cache.text.utf8.count > 上限 → .full(fileTooLarge, cache: nil)
  │         └─ → .full(content: cache.text, cache: cache)
  └─ デコード失敗 → .full(unsupportedFormat, cache: nil)
```

## NormalizedTextCache

`init(data:normalizeFully:oneShotLoad:)` は次の順で処理する。

- 100MB（`NormalizedTextCache.maxFileSizeBytes`）を超えたら `fileTooLarge` を投げる
- 同一内容スキップ用の `dataHash`（SHA256）を計算する。`oneShotLoad` のときは省く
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

| ファイル種別 | 上限 | 判定場所 |
|------------|------|---------|
| バイナリ (image/pdf) | 50MB | `ContentLoader.maxFileSizeBytes` |
| 行・ブロック指向テキスト (csv/tsv/code/markdown/xml) | 100MB | `NormalizedTextCache.maxFileSizeBytes` |
| 非行指向テキスト (mermaid/svg/html) | 10MB（QuickLook は 2MB） | `ContentLoader.maxTextFileSizeBytes` / `maxOneShotTextFileSizeBytes` |
| XSL を解決できる xml（全量読み込みへ切り替え） | 20MB（QuickLook は 2MB） | `ContentLoader.maxXMLTransformSizeBytes`。超えたら切り替えずにチャンク読み込みのまま描く |

## エンコーディング対応

デコードは `NormalizedTextCache` の init で 1 回だけ行い、以降は正規化済みのテキストを切り出すだけである。
次のエンコーディングに対応し、どれもチャンク読み込みできる。

- UTF-8（BOM の有無を問わない）
- UTF-16 / UTF-32（LE・BE、BOM 付き）
- UTF-16（BOM なし。NUL の位置から endian を推定する）
- Shift_JIS / EUC-JP などのレガシーエンコーディング（`NSString.stringEncoding(for:...)` で推定する。
  推定できなければ `unsupportedFormat` で拒否する）
