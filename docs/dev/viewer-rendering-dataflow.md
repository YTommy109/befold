# ビューア描画データフロー（ファイル種別ごとの差異）

<!-- derived-from ./file-type-display.md -->
<!-- constrained-by ./text-loading-dataflow.md -->

本文書は「読み込んだコンテンツを WKWebView 上でどう描画し分けるか」を、ファイル
種別ごとに解説する。ファイル監視 → `DocumentSource` → WKWebView → `viewer.html` の
JS までを一気通貫で示すことを目的とする。

Swift 側の**読み込み**（チャンク分割・エンコーディング・サイズ制限）の詳細は
[テキスト読み込みデータフロー](./text-loading-dataflow.md)を参照。本文書は
その「読み込んだ後、どのレンダラ・どの同梱アセットで描画するか」を担当する。

## FileType — 種別・レンダラ・同梱アセット対応

`BefoldApp/BefoldCore/FileType.swift`。`enum FileType` は 9 ケース（`mmd /
markdown / svg / html / csv(delimiter:) / image(mimeType:) / pdf /
code(language:) / xml`）。plaintext は独立ケースではなく `.code(language: "plaintext")`
として表現する。拡張子→種別は `typeByExtension`（唯一の情報源）で決まり、未知
拡張子は plaintext へフォールバックする。`jsValue` が JS へ渡す type 文字列。

| FileType | 代表拡張子 | `jsValue` | レンダラ / 同梱アセット |
|---|---|---|---|
| `.mmd` | mmd, mermaid | `mmd` | mermaid.min.js（遅延ロード） |
| `.markdown` | md, markdown | `md` | markdown-it + DOMPurify + highlight.js |
| `.svg` | svg | `svg` | `svgDataURI()` で `<img>` 化（外部ライブラリ無し） |
| `.html` | html, htm | `html` | 無し（別途「直接 HTML モード」あり） |
| `.csv` | csv / tsv | `csv` | `csv-html.ts` の `parseCsv` / `buildTableHtml`（自前） |
| `.image` | png, jpg, gif, webp, bmp, ico | `image` | `imageDataURI()` で base64 `<img>`（自前） |
| `.pdf` | pdf | `pdf` | viewer.html を通らず `PDFView` で描く（[PDF](./file-type-display.md#pdf)） |
| `.code` | swift, py, go, ts, json, yaml…（40+ 種） | `code` | highlight.js（common ビルド） |
| `.xml` | xml | `code`（XSL を解決できたら `xslt`） | WebKit 同梱の `XSLTProcessor`（[XML](./file-type-display.md#xmlxslt-変換)） |

`jsValue` から呼ばれる JS 描画関数（ビルダー）の対応は
[viewer.html の JS 分岐](#viewerhtml-の-js-分岐)の表を唯一の情報源とする。

種別が描画方針を分岐させるプロパティ:

- `isBinaryContent`（`.image` / `.pdf` のみ true）: バイナリとして読み込む（image は base64、pdf は `Data` のまま）
- `isRenderable`（`.code` 以外 true）: `.code` はソース表示のみでレンダリング切替不可
- `supportsSourceMode`（`isRenderable && !isBinaryContent`）: mmd/md/svg/html/csv が
  ソース ↔ レンダリング切替の対象
- `isChunkable`（`.csv` / `.code` / `.markdown` / `.xml` のみ true）: 行/ブロック単位で段階
  描画できる。mmd/svg/html/image/pdf は全量描画

## 読み込み側の 3 分類（概要）

`BefoldApp/BefoldCore/ViewerLoadPipeline.load(...)` が種別を 3 つに分けて `Outcome`
（`.missing` / `.chunked` / `.full` / `.binary`）を返す。詳細は
[テキスト読み込みデータフロー](./text-loading-dataflow.md)。

| 分類 | 対象 | 読込方法 | サイズ上限 |
|---|---|---|---|
| バイナリ | image / pdf | image は `ContentLoader.load` で base64 → `.full`、pdf は `ContentLoader.loadData` で `Data` → `.binary` | 50MB |
| 非行指向テキスト | mmd / svg / html | 全量読込 → `.full` | 10MB（QuickLook 1 回描画時は 2MB） |
| 行指向テキスト | csv / code / markdown / xml | `StringChunkReader` で先頭チャンク → `.chunked` | 100MB（`NormalizedTextCache.maxFileSizeBytes`。超過時は `fileTooLarge` で reject） |

## viewer.html の JS 分岐

<!-- derived-from #filetype--種別レンダラ同梱アセット対応 -->

viewer 用 JS のソースは `BefoldApp/viewer-src/` にあり、責務で 2 分割されている。
esbuild が `BefoldApp/BefoldKit/Resources/viewer-bundle.js` へ 1 本にバンドルする
（詳細は [`../../BefoldApp/viewer-src/README.md`](../../BefoldApp/viewer-src/README.md)）。

- `BefoldApp/viewer-src/` の各モジュール: 関心ごとに 1 つ（`render.ts` /
  `renderers.ts` / `zoom.ts` / `find.ts` など）。純粋な計算と DOM 操作は
  同じ関心の中に同居する。
- `BefoldApp/viewer-src/index.ts`: バンドルのエントリ。`expose.ts` の
  `exposeGlobals()` で Swift から呼ぶ関数を `globalThis` に載せ、初期化を行う。

`async function render(content, type, lang)`（`render.ts`）が描画の起点。
`#diagram-wrap` からクラスを一括除去 → 描画形（shape）で分岐する。

| type | ビルダー | JS ヘルパー |
|---|---|---|
| `mmd` | `_renderMmd`（`<pre class="mermaid">`） | `mermaidTheme` |
| `svg` | `_renderSvg`（img + zoom wrap） | `svgDataURI` |
| `html` | `_renderHtml`（sandbox iframe, srcdoc） | — |
| `csv` | `_renderCsv`（table） | `parseCsv`, `buildTableHtml` |
| `image` | `_renderImage`（fit + img） | `imageDataURI`, `imageFitSize` |
| `xslt`（XSL を解決できた xml） | `_renderXslt`（XSLT 変換結果） | — |
| `code` | `_renderSource` | `renderCodeHtml`（highlightCode + 行番号 table） |
| 既定（md 等） | `_renderMarkdown`（`md.render` + DOMPurify） | `sanitizeRenderedHtml`, `highlightCode` |

分岐後、全種別共通で `await _mmdRunMermaid()` が走り、Markdown 内の ` ```mermaid `
フェンスも拾って SVG 描画する（mermaid.min.js は初回だけ `_mmdEnsureMermaidLoaded`
で遅延ロード）。その後 `_annotatePathRefs` → `_mmdResolveReferences` → 検索・
ズーム・スクロール復元へ続く。

**描画形（shape）が分岐の単一の情報源**: `render` は type と表示モードから
`renderShape(type, mode)`（`render-shape.ts` の純粋関数）で「いま描く形」を 1 回だけ決め、
その値でビルダーを選ぶと同時に `_mmdDocument.recordShape` で記録する。差分が組み上がった
場合だけ `_renderDiffHtmlIfAvailable` が `'diff'` へ上書きする。

| shape | 描画 | 追記（`appendChunk`） |
|---|---|---|
| `markdown` | `_renderMarkdown` | `insertAdjacentHTML(md.render(chunk))` |
| `csv-table` | `_renderCsv` | `<tbody>` に行追記 |
| `csv-source` | `_renderSource`（`renderCsvSourceHtml`／レインボー着色） | `csvSourceInnerHtml` で行追記 |
| `code` | `_renderSource`（`renderCodeHtml`） | `codeChunkInnerHtml`（前方文脈付き highlight.js）で行追記 |
| `diff` | `_renderSource`（差分 HTML） | 追記しない（蓄積のみ） |
| `mmd` / `svg` / `html` / `image` | 各ビルダー | `isChunkable == false` のため来ない |

**ソースモード**: `renderShape` が `mode === 'source'` かつ type が code/image
以外を `code`（CSV だけ `csv-source`）へ写す。コード種別は常にソース表示なので、
モードによらず `code` になる。ソース表示の入口は `_renderSource` の 1 本だけで、
種別ごとの言語写像は `_sourceLanguage`（xml/markdown/plaintext）が持つ。

**`appendChunk` は type で分岐しない。** 追記先は `recordShape` で記録した描画形だけで決める。
同じ type でも表示モードや差分の有無で DOM の形が変わるため、type から推し直すと
`render` 側の判定と食い違う（ソース表示中の Markdown 追記が描画済み HTML として
挟まる = TASK-414）。DOM の形（`table.diff-table` や `pre code.csv-source`）を
探す判定も使わない。同じ形は markdown-it が `html:true` で通したユーザー
コンテンツにも現れる（TASK-339）。

Swift 側は追記時に表示モードを渡さない。`canConsumePendingAppend` が
`isSourceMode` を含む `RenderedStateMirror` 全体を比較しており、モードが変われば
追記ではなく全文 `render` へ倒れるため、追記時点の JS 側のモードは常に直前の
描画と一致している。

`viewer.html` は CSP を厳格化（`script-src 'self'`、インライン script 不使用）し、
読み込む script は `viewer-bundle.js` 1 本だけ。markdown-it / highlight.js /
DOMPurify は npm 依存としてこのバンドルに含まれる（取り込み口は
`viewer-src/vendor.ts`）。mermaid.min.js のみバンドルへ入れず、描画が必要に
なった時点で `viewer-src/mermaid.ts` が `<script>` を挿して遅延ロードする。

## 監視 → Store → WebView → JS の一気通貫

<!-- derived-from ./native-app-design.md#ファイル監視 -->

ファイル変更 1 回が画面更新に至るまでの呼び出しチェーン（関数名レベル）:

```text
FileWatcher(onChange:)                         [befold/FileWatching/FileWatcher.swift]
  ▼
DocumentSource.loadContent()  → loadGeneration++  [befold/Viewer/DocumentSource+Loading.swift]
  └ Task → performLoad(...)
        └ await ViewerLoadPipeline.load(...) → Outcome
        └ guard generation == loadGeneration        （stale 破棄）
        └ apply(outcome:...)
              ├ .chunked → content=firstChunk, contentRevision++, isTruncated
              ├ .full    → content=loaded.content, contentRevision++
              └ onContentReloaded?()                （ツールバー同期）
  ▼  @Observable の content / contentRevision / fileType / isTruncated が変化
SwiftUI 更新サイクル
ViewerWebView.updateNSView(...)                [befold/Viewer/ViewerWebView.swift]
  └ renderer.updateContent(content, contentRevision:, fileType:, ...)
ViewerRenderer.updateContent(...)              [BefoldRenderKit/ViewerRenderer+ContentUpdate.swift]
  ├ shouldEnterDirectHTMLMode → webView.load / loadFileURL   （HTML 直接ロード）
  ├ pendingAppend あり → applyAppend(...)                    （段階読込追記）
  └ needsRender(差分あり) → applyRender(...)
ViewerScriptDispatcher.applyRender(...)        [BefoldRenderKit/ViewerScriptDispatcher.swift]
  ├ ViewerRenderOptions(...)                    （表示オプションのスナップショット）
  ├ scripts.evaluate(renderScript(content, type, lang, options))
  │                                            → JS: render(content, type, lang, options)
  └ recordRendered(...)                         （描画済みミラーの確定）
```

```mermaid
sequenceDiagram
  participant FW as FileWatcher
  participant VS as DocumentSource
  participant VW as ViewerWebView
  participant R as ViewerRenderer
  participant JS as viewer.html (render)
  FW->>VS: onChange
  VS->>VS: loadGeneration++ / performLoad
  VS->>VS: ViewerLoadPipeline.load → Outcome
  VS->>VS: apply(outcome) → content / contentRevision++
  Note over VS,VW: @Observable 変化で SwiftUI 更新
  VW->>R: updateContent(content, contentRevision, fileType, …)
  R->>R: needsRender 差分判定
  R->>JS: render(content, type, lang, options)
  JS-->>R: 描画（type ごとの分岐）
```

段階読込（「続きを読み込む」）: JS のボタン → postMessage `loadMoreLines` →
`ViewerRenderer.handleLoadMoreLines()` → `delegate.rendererDidRequestMoreLines`
→ `DocumentSource.loadMoreLines()`（content 追記・contentRevision++）→ 再び
`updateContent` → `applyAppend` → `appendChunkScript`
→ JS: `appendChunk(chunk, type, lang, truncation)`。

## 表示オプションの渡し方

表示モード・行番号・差分・段階読み込みの状態・文書 ID・復元するスクロール位置は、
描画のたびに `ViewerRenderOptions` へまとめ、`render()` の第 4 引数で渡す（TASK-946.3）。
JS は描く前にこの値を状態へ書き込む（`viewer-src/render-options.ts`）。

- 前回と同じ値でも省かずに送る。Swift は送ったかどうかを覚えない。描画済みミラーは
  「描き直すか」の判定（`needsRender` / `canConsumePendingAppend`）にだけ使う。
- 追記は `appendChunk()` の第 4 引数で段階読み込みの状態だけを渡し、JS は追記の前に反映する。
- 第 4 引数を持たない `render()` は JS 内部の再描画（カラースキームの変更など）で、
  いまの状態のまま描き直す。
- QuickLook の 1 回描画も同じ形で渡す（レンダリング表示・行番号なし・差分なし）。
- 文書 ID は窓が文書ごとに振る番号（`DocumentRecord.documentID`）で、リネームでは変わらない。
  JS は倍率の通知にこの ID を載せて返し、窓は ID から記録を引いていまのパスへ保存する。
  描画が別の文書への切替かを決める判定（`RenderedStateMirror.isFileOrModeSwitch`）も ID で比べ、
  ID が無いとき（QuickLook）だけパスで比べる。リネームの後で JS や描画済みミラーへ知らせ直すものは無い（TASK-947.3）。

## 設定値の注入

コードフォント・CSV の数値表示・検索トグル・見出しジャンプのレベル・倍率・ズームの範囲と刻みは、
viewer.html の読み込み前に user script（atDocumentStart）で `window._mmd*` へ注入する。
組み立ては `ViewerWebViewFactory.userScriptSources` の 1 か所にある。

- **読み込みのたびに、その時点の値で作り直す。** 窓のライブ値は `SurfaceSettingsProjector` が持つ。
  直接 HTML モードから戻って viewer.html を読み直すとき（`ViewerRenderer.reloadViewerHTML`）、
  この値から user script を差し替えてから読み込む。生成時の値を使い回すと、その後に変えた設定が戻る（#813）。
- 更新元は 4 つある。コードフォントと CSV の数値表示はアプリ側（`WebViewDocumentRenderer`）から
  projector を経由して送る。検索トグルと見出しレベルは JS が持ち主で、postMessage で届いた値を写す。
- ズームの範囲と刻みの情報源は Swift の `ZoomLimits` だけにある。`zoom.ts` は注入された
  `window._mmdZoomLimits` を読み、数値を持たない。

## JS 評価の口

Swift から viewer の JS への評価はすべて `ViewerScriptPort`（`ViewerRenderer.scripts`）を通す。

- `send` は viewer.html の準備完了（`ViewerReadinessGate`）まで保留し、失敗を用途ラベル付きでログに残す。
  アプリ側の操作（ズーム・検索・ジャンプ・スクロール位置の取得）、行の表示、
  参照解決の応答、倍率と設定の投影がこれを使う。
- 描画の dispatcher と QuickLook の 1 回描画は準備完了を待った後に呼ばれるので、保留しない
  `evaluate(_:label:on:)` と完了を待つ `call(_:label:on:)` を使う。
- 迂回は `ViewerScriptPortGuardTests` がソースを走査して検出する。

## JS 契約の単一情報源: ViewerBridge

`BefoldApp/BefoldKit/ViewerBridge.swift` が Swift → JS の関数名・メッセージ名を
一元管理する（`ViewerBridgeTests` が `viewer.html` 側定義と突合する）。
JS → Swift のメッセージ名は `ViewerBridgeMessage`（`BefoldApp/BefoldKit/ViewerBridgeMessage.swift`）が持つ
（`ViewerBridgeContractTests` が JS 側の postMessage 呼び出しと突合する）。

- 描画呼び出しの組み立て: `renderScript` / `appendChunkScript` は
  共通の `callScript` に集約し、`fn(<JSON化content>, '<type>', <JSON化lang または null>, <JSON化オプション>)`
  を生成する。`lang` は `FileType.renderLangArgument`（code=言語名 / csv=区切り文字 / image=MIME）のみ。
  content とオプションは `JSONEncoder` でエスケープし JS インジェクションを防ぐ。
- JS → Swift メッセージ: `zoomChanged` / `findOptionsChanged` / `jumpLevelsChanged` /
  `referenceActivated` / `referenceContextMenu` / `loadMoreLines` /
  `resolveReferences`。ペイロードキーは `ViewerBridgeMessage.PayloadKey` 列挙で契約化する。
- `awaitRenderScript`（`callAsyncJavaScript` 用）は QuickLook の 1 回描画ホストが
  render 完了を await するために使う（[QuickLook 拡張](./quicklook.md#oneshot-描画完了検知)参照）。

Markdown 内ローカル画像の data URI 化などの content 前処理は
`RenderableContent.make(...)`（`MarkdownImageEmbedder`）を通してから
`renderScript` に渡される。
