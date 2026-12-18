# ファイル種別ごとの表示仕様

<!-- derived-from ./native-app-design.md#表示仕様 -->

befold が各ファイル種別をどう描き分けるか（読み込み経路・変換・表示幅）の現在仕様。
操作 UI（ズーム・検索・ジャンプ・表示モード・サイドバー）は
[ビューアの操作 UI](./viewer-ui.md) を参照。描画のデータフローは
[ビューア描画データフロー](./viewer-rendering-dataflow.md) が扱う。

## 共通

viewer.html・style.css・mermaid 初期化設定は BefoldKit の `Resources/` に同梱する。

- **mermaid 初期化**: `startOnLoad: false`、全ダイアグラム種別 `useMaxWidth: false`、`theme: 'default'`
- **その他ファイル種別**: SVG / HTML / CSV・TSV / 画像 / 各種ソースコードは
  `FileType` の判定に従い、ソースコードは highlight.js でシンタックスハイライトする

### キャンバス（地）の所有者

既定では地の色は `ViewerTheme.canvas`（ウィンドウ背景）が唯一の定義で、`WKWebView` は
透過・CSS も地を塗らない。これによりネイティブ部分と WebView 部分が構成上必ず同色になる。

**外部の HTML 文書（`.html` / `.htm` のレンダリング表示）だけがこの例外**で、
ブラウザと同じく文書が canvas ごと所有する（`ViewerWebViewFactory.setDocumentOwnsCanvas`）。
透過のままだと、明るい背景を前提に文字色だけを指定した HTML がダークキャンバス上に
載って読めなくなるため。

- **適用先**: 直接ロード経路（`DirectHTMLModeController` の enter / exit）と、
  viewer.html 内の iframe 経路（QuickLook 等、`OneShotRenderer`）の両方
- **iframe の子文書**: 子自身の `color-scheme` 宣言に従って WebKit が塗り分けるため、
  CSS 側の手当ては持たない
- **ソース表示中の HTML**: befold がコードとして描くので該当しない

### HTML のスクリプト

HTML のレンダリング表示では、文書内の JavaScript を実行しない（`DirectHTMLModeController.enter`）。
ブラウザなら実行される `script` 要素を含む HTML では、スクリプトを実行していないことを伝える
1 行の案内（`HTMLScriptsDisabledNotice`）を面の下に出す。案内が無いと、スクリプトで中身を
組み立てるページの欠けが befold の不具合に見える（TASK-957）。

- **数えるもの**: `type` が無い・空・JavaScript の MIME・`module` の `script` 要素
  （`HTMLScriptDetector`）。JSON-LD などのデータ、コメントの中、`onclick` などの属性は数えない
- **出す条件**: レンダリング表示のときだけ（`ViewerContentState.showsScriptsDisabledNotice`）。
  ソース表示では出さない。判定は本文と同時に確定するので、ファイルの切替と再読み込みに追従する
- **QuickLook**: 案内を出さない

### 印刷・PDF 保存

画面用レイアウトは `body`（`height: 100vh`）の中で `.viewer` が `overflow: auto` の
スクロールコンテナになる構造のため、そのまま印刷すると document が 1 画面分の高さしか
持たず、見えている範囲だけで切れる。

`style.css` の `@media print` が印刷時だけ高さの制約と入れ子の overflow を解き、
画面に重ねるだけの UI（検索バー・切り詰めバナー・ズームコントロール）を消す
（TASK-626）。回帰は `scripts/webview-smoke.swift` が実際に PDF を作って
出た段落数を数えることで見る。

## Mermaid・Markdown

- **`.mmd` の扱い**: 全文を `<pre class="mermaid">` に渡し mermaid.js に処理させる
- **`.md` の扱い**: markdown-it.js で markdown → HTML 変換する。
  ` ```mermaid ` フェンスは markdown-it のカスタムレンダラーで `<pre class="mermaid">` に
  出力し mermaid.js が SVG 描画する
- **フロントマター（TASK-935）**: 文書の 1 行目が `---` で、後に同じ形の `---` の
  閉じ行があれば、その間を閉じた折りたたみ（`<details class="front-matter">`、見出しは
  「フロントマター」）の中の YAML コードブロックとして描く（`viewer-src/markdown.ts` の
  `frontMatter`）。素の CommonMark のように水平線・段落・Setext 見出しにはしない。
  閉じ行が無い文書、インデントや引用の中の `---`、段階読み込みで足す続きのチャンクの
  先頭にある `---` は対象外で、従来どおり水平線などになる。検索の現在の一致が閉じた
  `<details>` の中にあれば開く（`viewer-src/find-host.ts` の `moveFindHighlight`）。
  コードブロックは開きから閉じまでのソース行を持つので、レンダリング差分では
  フロントマターの変更も 1 ブロックとして色付けされる。再描画（ファイルの変更検知を含む）の
  たびに折りたたみは閉じた状態に戻る

## XML（XSLT 変換）

### スタイルシートの解決（TASK-596）

同ディレクトリに XSL スタイルシートがあるときだけ XSLT 変換して表示する。
スタイルシートの探索は `XSLStylesheetResolver` が担い、次の順に見る。

1. `<?xml-stylesheet?>` 処理命令の href（プロローグに限る）
2. 同名 `.xsl`
3. 法令標準XML なら同梱の `japanese-law.xsl`（後述）

どれも無ければ従来どおりソースコード表示に落ちる。

### 種別と表示モード

**`.xml` は `FileType.xml`**（レンダリング表示を持つ種別）で、スタイルシートの有無に
かかわらずレンダリング／ソースの切替を持つ。

- **表示モードの可否は種別だけで決め切る**（ADR 0002 段 2 の導出）。
  `ViewerCapabilities.canSelectPreviewMode` は `isRenderable` しか見ないため、
  ここを `.code` にするとツールバーがソース表示に固定される
- 解決できなかった場合のレンダリング表示は、ソース表示と同じハイライト済みコードになる
  （`FileType.xml.jsValue == "code"`）
- `.plist` / `.xsl` / `.xslt` は XSL を伴わないので `.code(language: "xml")` のまま

### 描画形の差し替え

**変換できたかどうかは拡張子から決まらないので `FileType` には載せない。**

- 描画直前に `RenderableContent.make` が `{"xml":…, "xsl":…}` の JSON を組み、
  render() の第 2 引数を `ViewerXSLTBridge.renderType` へ差し替える
- `RenderableContent.Renderable` が持つのは `FileType` ではなく JS のトークン
  （`type` / `lang` の文字列）なので、**描画形を `RenderedStateMirror` へ記録する誤りは
  コンパイルエラーになる**（ミラーは丸ごと比較で再描画要否を決めるため、描画形を
  記録するとフル再描画が止まらない）
- Swift↔JS の契約（type トークンと JSON キー）は `ViewerXSLTBridge` が単一の情報源で、
  `ViewerXSLTBridgeContractTests` が viewer-bundle.js を読んで照合する

### 変換とエラー

- 変換そのものは viewer 側の `_renderXslt` が WebKit 同梱の `XSLTProcessor`
  （XSLT 1.0）で行い、出力は markdown と同じ `sanitizeRenderedHtml`（DOMPurify）を
  通してから差し込む
- xml か xsl が不正なら `#mmd-error` に理由を出し、原文のソース表示へ落とす
- 次の場合は差し替えない
  - 兄弟ファイルを読めないホスト（QuickLook / `RendererFeatures.allowsSiblingFileReads` が false）
  - 追記チャンク・切り詰められた内容（構文として閉じておらず必ずパースエラーになる）

### 全量読み込みとサイズ上限

**XSL を解決できる XML はチャンク読み込みしない**（TASK-608）。
`.xml` は `FileType.isChunkable` が true で、1000 行（`StringChunkReader.linesPerChunk`）を
超えると打ち切られるため、放置すると実在の文書では変換経路を一度も通らない
（実測: e-Gov 法令XMLは最小の日本国憲法 1,476 行でも該当する）。

- **判定**: `ViewerLoadPipeline.needsWholeDocument` が先頭チャンクを読んだ直後に行い、
  全量読み込み（`.text`）へ切り替える。`FileType.isChunkable` に持たせないのは、
  XSL の有無が拡張子から決まらないため
- **上限を超える場合**: 切り替えるとサイズ上限が 100MB から
  `LoadShape.xmlTransform` の上限（本体 20MB / QuickLook 2MB）へ下がるので、
  それを超えるものは切り替えず従来どおり段階描画する——変換はできないが
  `fileTooLarge` の空表示よりソースが読めるほうがよい

**本体の 20MB は XSLT 変換に載る XML 専用の上限**（`LoadHost.sizeLimit(for:)` の `xmlTransform` 行、
TASK-609）。

| 対象 | 上限 | 理由 |
|---|---|---|
| XSLT 変換する XML（本体） | 20MB | XSLT の出力は素の HTML。実測は 17.0MB の法令XMLで 1.53 秒 / WebContent 686MB |
| mmd / md / svg / html | 10MB（共有、据え置き） | mermaid 描画で桁違いに重い（1MB で WebContent 901MB） |
| QuickLook | 2MB（据え置き） | appex に 20MB 分のメモリを抱えさせない |

### 法令標準XML（TASK-597）

**法令標準XML（e-Gov 法令検索の法令XML）だけは、スタイルシートを befold が供給する**。
e-Gov は表示用 XSLT を配布しておらず、法令XMLには処理命令も同名 `.xsl` も
付いてこないため、`XSLStylesheetResolver` の最後の候補として
`JapaneseLawStylesheet` が同梱の `Resources/japanese-law.xsl` を返す。
文書に添えられた `.xsl` が常に優先される（利用者が置いたものを内蔵版が上書きしない）。

- **判定は namespace ではできない**: 法令標準XMLスキーマ v3 は `targetNamespace` を
  宣言しておらず、ルート要素 `Law` も無名前空間にある。代わりに「ルート要素が `Law` で
  必須属性 `Era` と `Num` を持つ」ことで判定し、走査はルート要素の開始タグに限る
- **見た目の分担**: XSL は構造とクラス名（`.law-*`）だけを決め、見た目は `style.css` が持つ
  （XSL に `<style>` を埋めると DOMPurify を通るうえ見た目の定義が二重化する）

## PDF

### 読み込み

viewer.html を通らない。読み込みは `Data` のまま（`ViewerLoadPipeline.Outcome` の
`.binary`。base64 化しないのは `PDFView` が `Data` を直接受けられるため）運び、
`PDFPreviewView` が `PDFView` で描く（ADR 0009）。
PDF として開けないデータは `RejectReason.damagedDocument` で拒否する
（読み込みは成功しているため、見なければ黙って空白になる）。

### 検索とジャンプ

**PDF でも文書内検索ができる**（TASK-570）。実体は PDFKit の `beginFindString` で、
可否は `FileType.supportsFind`（画像 false / PDF true）が決める——`!isBinaryContent`
で判定すると、PDF を開けた瞬間に検索対象のテキストを持たない画像まで一緒に開く。
ジャンプは見出し構造の抽出が別に要るので `canJump` を `!isBinaryContent` で
閉じたまま（画像も同様）。

### 見え方

全ページを縦に連ねて描き（`.singlePageContinuous`）、スクロールはページ境界で止まらず
連続する。当初は 1 ページずつ描いてホイールをページ送りへ振り替えていたが、
ページが瞬時に切り替わる体感の悪さから連続スクロールへ改めた（TASK-567）。

- **`autoScales` は使わない**: 連続スクロールでの `PDFView` の自動追従は幅基準で、
  ページの下端が画面外に出る（実測: 面 400x500 / Letter でページ高 517.65pt）
- **倍率**: 面（`ZoomingPDFView`）が「1.0 = フィット」の意味で覚え、ウィンドウの
  リサイズや回転への追従は `ZoomingPDFView.layout` が毎レイアウトで入れ直す。
  ⌘0 で 1.0（フィット）へ戻す。フィットは**ページ全体が収まる倍率**で、文書内で
  いちばん大きいページに合わせる（ページごとに合わせ直すと、スクロール中に倍率が動く）
- **ページの影は描かない**: 連続では全ページ分の影が乗り、描画コストの大半を占める
  （実測: 231 ページで 36.5ms → 4.3ms）

### スクロール位置

表示位置は 0 が先頭・1 が末尾で、`PDFView` のスクロール座標との向きの変換は
`PDFSurfaceLayout.scrollOffset(forFraction:in:)` が持つ。

**スクロール座標の向きは決め打ちせず面に訊く**（`PDFSurfaceLayout.scrollsDownward(in:)`）。
macOS 26 までは documentView が非反転で下へ行くほど y が小さく、macOS 27 で
反転した（TASK-628 の実測）。表示位置・送り量・復元位置の 3 つが同じ事実を
別々のリテラルとして抱えていたため、OS が変わった時点で 3 箇所とも静かに逆を向いた。

### 記憶する状態

| 状態 | 記憶の範囲 | 置き場 |
|---|---|---|
| 表示位置（文書全体に対する 0…1） | ウィンドウの生存期間 | `WindowPresentationMemory` |
| 90 度回転（右上に重ねた `PDFRotationOverlay` の 2 つのボタン。文書全体に効く） | ウィンドウの生存期間 | `WindowPresentationMemory` |
| 倍率 | per-file で永続（内容に依存しないユーザーの意図なので、従来どおり） | `ZoomStore` |

回転として記憶するのは**ファイル自身の向き（各ページの `/Rotate`）にユーザーが足した角度**で、
ページの最終的な角度ではない。記憶が無い（既定値 0）ときはファイルの向きのまま出るので、
縦長の枠に `/Rotate 90` を付けた横長ページも横長で表示される。ページごとに向きが違う文書は、
全ページへ同じ角度を足すのでページ間の差が保たれる（#742）。手で回した角度はライブ値にも
追随するので、ファイルの変更で再読込しても戻らない。

## CSV・TSV

### 数値列の書式

テーブル表示では列単位に書式を判定する（`viewer-src/csv-columns.ts` の
`classifyCsvColumn`）。二段構えになっている。

1. **第 1 段**: 「非空セルがすべて数値」を満たす列は右寄せ + `tabular-nums`
2. **第 2 段**: 次の拒否条件をすべてくぐった列だけ、整数部に桁区切りを入れる
   - 1,000 以上の値が無い
   - 先頭ゼロ
   - 全セル同じ桁数で 4 桁以上
   - 4 桁整数が全部 1900〜2100
   - 1 始まりの連番
   - ヘッダー名が否定語

**判定は「外さない」を優先**し、肯定側のヘッダー名マッチ（`price` / `金額` 等）は
使わない。値そのものは書き換えず、小数部は原文のまま残す。

- 判定はヘッダー + 先頭 200 データ行で確定させ、チャンク追記（`render.ts` の
  `appendChunk`）は `document-state.ts` の `_mmdCsvColumns` 経由で同じ判定を再利用する
- 無加工の原文はソース表示（`csv-source`）で見られる

### 数値表示の設定

桁区切りの有無と負の数の表記（通常 / ▲ / 赤字 / ▲+赤字）を設定ウィンドウから選べる
（`CsvNumberFormatPreference`。app-global、UserDefaults キーは
`CsvNumberGrouping` / `CsvNegativeStyle`）。右寄せは設定にせず常時。

- **どの列が金額かは推測しない**: 設定そのものが意図を運ぶと考えて、上の第 2 段を
  通った列すべてに適用する（コードとみなされた列には桁区切りも ▲ も赤字も掛からない）
- **全窓への即時反映**: `GlobalDisplayBroadcaster.applyCsvNumberFormatToAllWindows` で
  開いている全窓へ反映する。コードフォントと違い CSS 変数では表せない（セルの HTML
  文字列そのものが変わる）ため、viewer 側の `_mmdInitCsvNumberFormat` が現在の文書を
  描き直す
- **QuickLook**: 拡張には設定が届かないので、既定（桁区切りオン・通常表記）で描く

### 列幅の変更

CSV・TSV のレンダリング表示だけに列幅の操作を付ける。通常の Markdown 表には付けない。
状態と操作の所有者は `viewer-src/csv-resize.ts`。全体描画とチャンク追記の両方が同じ
`installCsvResize` を呼び、文書の切替は `render` が `prepareCsvResize` へ通知する。

- **初期幅**: 先頭最大 200 データ行を対象に、書式とセル内余白を含めて実測する。
  全列の最大幅の合計が表示領域（`.csv-scroll` の内容幅）に収まるなら幅を設定せず、
  自動レイアウトのまま内容を切り取らない。この判定は幅が未確定の間、チャンク追記や
  再描画のたびに行う。初回の測定中は本体の表を隠し、全行の自動レイアウトを避ける
  （実測: 10,000 行の描画が約 3.3 秒から約 0.4 秒。追記では読んでいる位置を保つため
  隠さない）。収まらない表は、その列の空白セルを除いた実測幅の
  90 パーセンタイルとヘッダー幅の広い方を採用し、40〜360px に制限する。ヘッダーにも
  上限を適用する。数値（`td.csv-num`）は標本の最大幅を下回らせず、上限も適用しない。
  `table-layout: fixed` で表示し、ウィンドウ幅に合わせて列を伸縮しない。
  チャンク追記でも既存の初期幅・手動幅を保持し、新しい列だけを初期化する。新しい列は
  その列のセルがある行だけを標本にするので、追記された行の値で測る
- **ドラッグ**: 各ヘッダーの右端 8px（最終列も含む）をつかむ。対象列だけを変更し、
  隣の列は伸縮しない。最小幅はズーム前の CSS px で 40px、上限は無い。ポインタ捕捉により表外で
  放しても終了し、再描画時も進行中のドラッグを解除する
  - **カーソルと選択の抑止は表の外の全面オーバーレイ**（`body` 直下の `.csv-resize-overlay`）
    で行い、表へクラスやスタイルを触らない。`cursor` や `user-select` は継承プロパティで、
    表で切り替えると全セルのスタイル再計算が走り、幅変更 1 回分かかる（実測で 10,000 行が
    約 0.15 秒、50,000 行が約 0.85 秒。ドラッグの開始と終了で引っかかっていた。TASK-669）
  - **行数が 2,000 を超える表は案内線**（`.csv-resize-guide`）だけをドラッグ中に動かし、
    幅は離したときに 1 回だけ確定する。2,000 行以下はライブで更新する。幅変更 1 回は
    全行の再レイアウトで行数に比例し、ライブ追従のフレーム時間は 1,000 行で 14ms、
    2,000 行で 20ms、10,000 行で約 105ms、50,000 行で約 0.6 秒だった。案内線にすると
    ドラッグ中は約 14ms（アイドル並み）で、確定の 1 回が 10,000 行で約 0.1 秒、
    50,000 行で約 0.34 秒。動かさずに離しただけの操作では幅も表のレイアウトも変えない。
    取り消し（`pointercancel`・捕捉の喪失・再描画）では確定しない
- **キーボード**: Tab で止まるハンドルは表全体で 1 つ（roving tabindex。列数ぶん
  止まると 100 列で Tab を 100 回押すことになるため）。初期は先頭列で、フォーカスした
  ハンドルへ移る。Option+左右（Alt+左右）で隣の列のハンドルへ移動し、左右キーで 10px ずつ
  変更、Enter でフィット。ハンドルは現在幅を持つ `separator`。幅に上限が無いので
  `aria-valuemax` は付けない。ラベル・操作ヒントは `ViewerBridge.uiStringsScript`
  と BefoldKit の文字列カタログから日英で注入する
- **長い内容**: 幅を設定した表では、初期幅・手動幅とも自動折り返しをせず、最終列も含めて
  列境界で省略記号を付けて切り取る。セル内の明示的な改行は保持する。印刷と PDF では
  列幅と切り取りを解除し、手動幅も無視して用紙の幅に収めて折り返す（紙はスクロールできない）。
  検索で切り取られた部分のヒットへ移るときは、そのセルだけ省略記号を外して内部スクロールし、
  次のヒットへ移るときと検索を終えるときに元へ戻す
- **フィット**: ダブルクリックまたは Enter で、ヘッダーと全読み込み済み行のうち
  最長のものに合わせる（画面外の行も含む）。同じ CSS の下に対象列だけの不可視の測定表を
  一時的に置くので、桁区切り・負数表記・等幅数字・余白も実際の表示から測る。
  測定表へ入れるのは表示上の長さ（全角は 2）が上位 200 個のセルとヘッダーだけ
  （全行を入れると実測で 10,000 行が約 0.3 秒、50,000 行が約 1.5 秒かかった。
  絞ると約 0.12 秒・約 0.6 秒で、選ばれる幅は全行測定と一致した。TASK-668）。
  残る時間は本体テーブルの再レイアウトで行数に比例する（上の「ドラッグ」の項）。
  初期幅の 360px 上限は適用しない。自動で追加読み込みはしない。
  チャンク追記後も幅を変えず、次のフィットで新しい行を含める
- **寿命**: 手動で変えた幅の持ち主は文書のパス。同じパスの再描画（ソース／プレビュー切替・
  ファイル保存による内容変更）とウィンドウのリサイズでは維持する。別のパス、
  またはパス不明（`null`）の再描画ではリセットする。手動で変えていない列は、再描画の
  たびに上記の初期幅の規則で測り直す。チャンク追記とウィンドウのリサイズでは測り直さない。
  内容変更で列数が減ったときは消えた列の幅を捨てる（列の位置で対応づけるので、
  途中に列が挿入されると手動の幅も 1 つずれる）。永続化も原文の変更もしない
- **横スクロール**: `.csv-scroll` がスクロールと右端の 32px の余白を単独で持つ。
  表自身のスクロールは解除する。横にはみ出す間は `viewer-src/csv-scrollbar.ts` が
  表と同期するスクロールバーを表示領域の下端に固定する。つまみは 6px、操作領域は
  12px、トラックは透明。「さらに読み込む」バナーの表示中はその上に置き、非表示に
  なったら下端へ移す。ウィンドウ幅・列幅の変更に追従し、全列が収まれば隠れる。
  ラベルは日英で注入し、モード・文書切替でイベントと監視を解除する。
  ウィンドウのリサイズで列幅や縦の表示位置を戻さない

## ファイル種別ごとの表示幅

`#diagram-wrap` は既定で幅 100%。種別ごとの差は `viewer-src/renderers.ts` が
付ける body クラスと `style.css` の規則で決まる。

| 種別 | body クラス | 幅の扱い |
|---|---|---|
| Markdown | `markdown-body` | 読み幅の上限 `980px`。本文内のダイアグラムは左寄せ |
| XSLT 変換した XML | `xslt-body` | Markdown と同じ上限 `980px` |
| CSV / TSV | `markdown-body` + `csv-body` | 上限なし（全幅）。列は内容から決めた初期幅または手動幅で、広ければ `.csv-scroll` 内を横スクロールする |
| Mermaid / SVG | なし | 全幅。図はズーム用ラッパー内で中央寄せ（SVG は `max-width: 100%` で幅に収める） |
| HTML | `html-body` | iframe を幅 100% で置き、レイアウトは文書自身が持つ |
| 画像 | `image-body` | 縦横ともウィンドウ内へフィット（寸法は `imageFitSize` が計算） |
| コード・ソース表示 | `code-body` | 全幅。長い行は折り返す（`pre-wrap` + `break-all`） |
| PDF | —（WebView を使わない） | ネイティブの `PDFView` が表示と拡大縮小を持つ |

CSV に `markdown-body` を付けるのは github-markdown-css の表の装飾を借りるためで、
`980px` の読み幅は Markdown 本文のためのもの。そのため CSV の上書きは
`#diagram-wrap.markdown-body.csv-body` として**詳細度で** `markdown-body` の規則に
勝たせ、style.css 内の記述順に依存させない（TASK-633。
`viewer-csv-columns.test.ts` がカスケードを評価して確かめる）。
