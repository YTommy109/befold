// 描画の入口(render)とチャンク追記(appendChunk)のディスパッチ。
// 「いま何の形を描いたか」の記録もここが持ち、書き手をこの 1 モジュールに閉じる。

import { buildLineNumberRows, codeChunkInnerHtml, lastLines } from './code-html.js';
import { csvRowsHtml, csvSourceInnerHtml, parseCsv } from './csv-html.js';
import { _mmdCsvNumberFormat } from './csv-number-format.js';
import { prepareCsvResize, installCsvResize } from './csv-resize.js';
import { _mmdDocPath } from './doc-path.js';
import { _mmdChunkTail, _mmdCsvColumns, _mmdDocument } from './document-state.js';
import { _mmdFind } from './find.js';
import { _mmdJump } from './jump.js';
import { markdownRenderer } from './markdown.js';
import { _mmdRunMermaid } from './mermaid.js';
import {
  _annotatePathRefs,
  _mmdInvalidatePendingRefs,
  _mmdResolveReferences,
  _walkTextNodes,
} from './path-refs.js';
import {
  _mmdSetBodyClasses,
  _renderCsv,
  _renderHtml,
  _renderXslt,
  _renderImage,
  _renderMarkdown,
  _renderMmd,
  _renderSource,
  _renderSvg,
} from './renderers.js';
import { _mmdLineReveal } from './reveal-line.js';
import { _mmdRestoreScrollPosition, _mmdScrollTarget } from './scroll.js';
import { hljs } from './vendor.js';
import { _mmdModeSwitch, _mmdViewOptions } from './view-options.js';
import { _mmdApplyZoom } from './zoom.js';

// 表示モードとファイル種別から「いま #diagram-wrap に描く形」を決める。
//
// この 1 つの値が render() の分岐と appendChunk() の追記戦略の両方の元になる。
// 判定が 2 箇所に分かれていた頃は、ソース表示中の追記が type だけで md と
// 判断され、行番号付きソースの下に描画済み Markdown が挟まった(TASK-414)。
//
// 返す値は追記戦略と 1 対 1 に対応する:
//   'code'       行番号付きコード表(ソース表示のテキスト種別と、常にソースのコード種別)
//   'csv-source' CSV/TSV のソース表示(列ごとのレインボー着色。独自の列構造を持つ)
//   'csv-table'  CSV/TSV のレンダリング表示(HTML テーブル)
//   'markdown'   Markdown のレンダリング表示
//   その他       種別名そのまま(mmd/svg/html/image。いずれも追記の対象外)
//
// 画像とコード種別はソース表示を持たないため、モードで形が変わらない。
// PDF は viewer.html を通らない(Swift 側が PDFView で描く / ADR 0009)ため、
// ここに現れる種別ではない。
function renderShape(type: string, mode: 'rendered' | 'source'): string {
  // 'xslt' はモードで形が変わらない。content が {xml, xsl} の JSON なので、
  // ソース表示にしたければ _renderXslt 側が xml を取り出して落とす必要がある
  // (ここで 'code' へ倒すと JSON がそのまま行番号付きで並ぶ)。
  if (type === 'xslt') {
    return 'xslt';
  }
  if (mode === 'source' && type !== 'code' && type !== 'image') {
    return type === 'csv' ? 'csv-source' : 'code';
  }
  if (type === 'code') {
    return 'code';
  }
  if (type === 'csv') {
    return 'csv-table';
  }
  if (type === 'md') {
    return 'markdown';
  }
  return type;
}

// appendChunk でのハイライトに与える前方文脈の行数。ブロックコメントや
// 複数行文字列がチャンク境界をまたいでも hljs が字句状態を再構築できる
// ようにするための固定サイズの先読み(詳細は codeChunkInnerHtml 参照)。
var CODE_CHUNK_CONTEXT_LINES = 200;

// render() / appendChunk() の末尾で検索を再描画後の内容に合わせ、モード切替の持ち越しフラグを返す。
// 持ち越しフラグはバーの開閉に関わらずここで必ず消費する(閉じている間に
// 溜めておくと、次にバーを開いたときに無関係な先頭リセットが起きるため)。
// consume() は破壊的読み出しなので、呼ぶのはこの 1 箇所だけにして、
// 得た値を検索とジャンプ(呼び出し側が _mmdJump.refresh へ渡す)の両方で使う(2 回呼ぶと
// 後の 1 回が必ず false を受け取り、片方だけモード切替を観測しない)。
// _mmdJump.refresh は開閉を見ずに必ず呼ぶ(描画中フラグを下ろす唯一の場所。jump.ts 参照)。
function _mmdFindRefreshAfterRender(): boolean {
  var modeJustSwitched = _mmdModeSwitch.consume();
  if (_mmdFind.isOpen()) {
    _mmdFind.refresh(modeJustSwitched);
  }
  return modeJustSwitched;
}

// 最後に始めた render の番号。図の描画を待つ間に次の render が DOM を置き換えると、
// 待っていた側の後処理は新しい DOM に走り、新しい文書の復元位置まで消費してしまう。
var _mmdLatestRender = 0;

// Swift の ViewerBridge.callScript は、lang が無い種別(md / mmd など)では第 3 引数を
// 省略して `render(content, 'md')` と呼ぶ。lang を省略可能にしてあるのはその呼び方を
// そのまま型にしたもので、appendChunk も同じ経路で呼ばれる(TASK-623.4)。
async function render(content: string, type: string, lang?: string): Promise<void> {
  _mmdLatestRender += 1;
  var generation = _mmdLatestRender;
  // 予告されていた文書パスをここで採用する。以後の per-file な通知(倍率)は
  // このパスをキーにする。render 開始より前に採用すると、まだ旧文書が DOM に
  // 出ている間の通知が新パスのキーで保存される。
  _mmdDocPath.adoptPending();
  prepareCsvResize(_mmdDocPath.current());
  // 描画の着地まで（mermaid の描画を await する間）DOM は既に差し替わっている。
  // 目印の列は列そのものが状態なので、ここで捨てておかないと前の文書の
  // n/N と現在位置ハイライトがその間ずっと表示され続ける。
  _mmdJump.invalidate();
  _mmdFind.invalidate();
  // DOM を書き換える前に、内部再描画(カラースキーム変更時など)向けの
  // フォールバック復元位置として現在位置を退避する(_mmdRestoreScrollPosition 参照)。
  var scrollTargetBeforeRender = _mmdScrollTarget();
  var fallbackScrollTop = scrollTargetBeforeRender ? scrollTargetBeforeRender.scrollTop : 0;
  _mmdDocument.record(content, type, lang);
  // 初回チャンクも LineChunkReader の強制分割で改行なしのまま渡ることがあるため、
  // appendChunk と同じ判定式で実際の末尾を見る(true 固定だと最初の強制分割で
  // 継続行の結合判定を誤る)。
  _mmdChunkTail.record(content);
  // いま描く形をここで 1 回だけ決め、appendChunk が読む記録にする。分岐へ入る前に
  // 記録するのは、どの経路を通っても記録が確定するようにするため(後で入れ直すと、途中で
  // 返る経路だけ前回の値が残る)。差分を組んだ場合だけ _renderSource / _renderCsv / _renderMarkdown が 'diff' を返し、下で上書きする。
  var shape = renderShape(type, _mmdViewOptions.mode());
  _mmdDocument.recordShape(shape);
  // CSV の列書式も同じ位置で捨てる。いまのディスパッチでは csv-table は必ず
  // _renderCsv を通って下で入れ直すため、この reset が無くても表示は変わらない
  // (実測: reset を外しても列判定のテストは全通しする)。それでも置くのは、
  // 「分岐へ入る前に確定させる」という recordShape と同じ約束を、途中で返る経路が
  // 増えたときにも保つため。判定を DOM から読み直す形にはしない。
  _mmdCsvColumns.reset();
  // 以降で #diagram-wrap を作り直すため、旧 DOM を指す未応答の解決バッチを無効化する。
  _mmdInvalidatePendingRefs();
  // #mmd-error と #diagram-wrap は viewer.html に静的に置かれており、
  // バンドルを読む時点で必ず存在する(非 null 表明の理由は truncation.ts と同じ)。
  var errorPanel = document.getElementById('mmd-error')!;
  errorPanel.style.display = 'none';
  errorPanel.textContent = '';
  var diagramWrap = document.getElementById('diagram-wrap')!;
  diagramWrap.style.display = 'block';

  // 分岐前に一括で外し、各分岐は自分のクラスを add するだけにする。
  _mmdSetBodyClasses(diagramWrap);

  // 描画形ディスパッチ。中身の組み立ては各ビルダーに委ね、ここでは選ぶだけにする。
  if (shape === 'code' || shape === 'csv-source') {
    _mmdDocument.recordShape(_renderSource(diagramWrap, content, type, lang, shape));
  } else if (shape === 'mmd') {
    _renderMmd(diagramWrap, content);
  } else if (shape === 'svg') {
    _renderSvg(diagramWrap, content);
  } else if (shape === 'html') {
    _renderHtml(diagramWrap, content);
  } else if (shape === 'xslt') {
    var xslt = _renderXslt(diagramWrap, content);
    _mmdDocument.recordShape(xslt.shape);
    if (xslt.error !== null) {
      errorPanel.textContent = xslt.error;
      errorPanel.style.display = 'block';
    }
  } else if (shape === 'csv-table') {
    var csv = _renderCsv(diagramWrap, content, lang);
    _mmdCsvColumns.record(csv.formats);
    _mmdDocument.recordShape(csv.shape);
  } else if (shape === 'image') {
    _renderImage(diagramWrap, content, lang);
  } else {
    _mmdDocument.recordShape(_renderMarkdown(diagramWrap, content));
  }

  await _mmdRunMermaid(diagramWrap);
  if (generation !== _mmdLatestRender) {
    return;
  }

  _annotatePathRefs();
  _mmdResolveReferences();
  // Measure columns after link annotation so opening CSV does not lay out the table twice.
  if (shape === 'csv-table') {
    var csvTable = diagramWrap.querySelector('table');
    if (csvTable) installCsvResize(csvTable);
  }
  var modeJustSwitched = _mmdFindRefreshAfterRender();
  var docSwitched = _mmdDocPath.land();
  _mmdApplyZoom();
  _mmdRestoreScrollPosition(fallbackScrollTop);
  // 復元位置より後: 別ファイルへ切り替えたら、ジャンプの先頭の目印を復元位置より優先して見せる。
  _mmdJump.refresh(modeJustSwitched || docSwitched, docSwitched);
  // 復元位置とジャンプより後に行う: 行の指定はどちらよりも優先される。
  _mmdLineReveal.afterRender();
}

// 直近の内容をそのまま描き直す(カラースキーム変更などの内部再描画)。
// まだ何も描いていなければ何もしない(content() が null かどうかで判定する。
// hasContent() 経由だと、同じ判定でも型の上では content が null のまま残る)。
function _mmdRerenderCurrent(): void {
  var content = _mmdDocument.content();
  if (content === null) {
    return;
  }
  // 完了を待つ呼び出し元が居ない内部再描画。握り潰しではなく「待たない」ことを void で明示する。
  void render(content, _mmdDocument.type(), _mmdDocument.lang());
}

// Swift(evaluateJavaScript)から名前で呼ばれる入口。注入済みの数値表示設定を読んで
// 反映し、**現在の文書を描き直す**。桁区切りと負の数の表記はセルの HTML 文字列
// そのものを変えるため、CSS 変数を書くだけで済む _mmdInitCodeFont と違って
// 再描画なしには反映できない。まだ何も描いていなければ描き直しは何もしない
// (_mmdRerenderCurrent が content null で返る)。
//
// この入口が csv-number-format.ts ではなく render.ts に居るのは、あちらから
// render.js を import すると循環になるため(モジュール側のコメント参照)。
function _mmdInitCsvNumberFormat(): void {
  _mmdCsvNumberFormat.adopt(window._mmdCsvGrouping, window._mmdCsvNegativeStyle);
  _mmdRerenderCurrent();
}

// Markdown はチャンク境界がブロック境界(コードフェンス外の空行)に揃えられているため
// (StringChunkReader の markdownBlocks)、チャンク単体を描画して末尾へ足せる(continuation で
// 文書先頭のフロントマター判定を切る)。全文の再描画は巨大ファイルで DOM を作り直してしまう。
// 以降の append*Chunk は、追記できたら true、DOM が見つからず何もしなかったら false を返す
// (false のとき appendChunk は _mmdChunkTail の記録も参照解決も行わずに戻る)。
function appendMarkdownChunk(diagramWrap: HTMLElement, text: string): boolean {
  var previousLastChild = diagramWrap.lastChild;
  var html = markdownRenderer().render(text, { continuation: true });
  diagramWrap.insertAdjacentHTML('beforeend', html);
  // 既存本文の再走査を避け、追記量に比例する仕事だけでパスを注釈する。
  var next = previousLastChild ? previousLastChild.nextSibling : diagramWrap.firstChild;
  while (next) {
    var node = next;
    next = node.nextSibling;
    _walkTextNodes(node, false);
  }
  // 追記分に ```mermaid フェンスがあれば描画する。render() と違い appendChunk は
  // 同期関数のため await せず、描画済みの図は対象外にする(全図の再描画を避ける)。
  void _mmdRunMermaid(diagramWrap);
  return true;
}

function appendCsvChunk(diagramWrap: HTMLElement, text: string, lang?: string): boolean {
  var csvRows = parseCsv(text, lang || ',');
  var tbody = diagramWrap.querySelector('tbody');
  if (!tbody) {
    return false;
  }
  // tbody は直前の querySelector で得たものなので、親は必ずその <table>。
  // instanceof で確かめるのは型を絞るためで、成立しない構成は起きない。
  var table = tbody.parentElement;
  if (!(table instanceof HTMLTableElement)) {
    return false;
  }
  var headRow = table.tHead && table.tHead.rows[0];
  var minCols = headRow ? headRow.cells.length : 0;
  // 後続チャンクに幅広行があればヘッダを拡張する。
  var maxNewCols = 0;
  for (var r = 0; r < csvRows.length; r++) {
    var csvRow = csvRows[r]!;
    if (csvRow.length > maxNewCols) {
      maxNewCols = csvRow.length;
    }
  }
  if (maxNewCols > minCols && headRow) {
    for (var c = minCols; c < maxNewCols; c++) {
      headRow.insertAdjacentHTML('beforeend', '<th></th>');
    }
    minCols = maxNewCols;
  }
  var firstNew = tbody.rows.length;
  tbody.insertAdjacentHTML('beforeend', csvRowsHtml(csvRows, minCols, _mmdCsvColumns.formats()));
  for (var r2 = firstNew; r2 < tbody.rows.length; r2++) {
    _walkTextNodes(tbody.rows[r2]!, false);
  }
  installCsvResize(table);
  return true;
}

// 強制分割(前チャンクが改行で終わらなかった)の場合、継続行は新しい行ではなく
// 前チャンク最終行の続きなので、生成した最初の行分を <tr> ごと追加せず既存の
// 最終行セルへ結合する(行番号の重複を防ぐ)。結合後に残る行の HTML を返す。
function joinContinuationRow(codeTable: HTMLTableElement, rowsHtml: string): string {
  var pendingRows = document.createElement('tbody');
  pendingRows.innerHTML = rowsHtml;
  var continuationRow = pendingRows.rows[0];
  if (!continuationRow) {
    return rowsHtml;
  }
  // HTMLCollectionOf に Array.prototype.at は無い（実測: .at(-1) へ
  // 書き換えると「改行で終わらなかったチャンクの続きは前の行に結合される」が落ちる）。
  // oxlint-disable-next-line unicorn/prefer-at
  var lastRow = codeTable.rows[codeTable.rows.length - 1]!;
  var lastContentCell = lastRow.querySelector('.line-content');
  var continuationContentCell = continuationRow.querySelector('.line-content');
  if (lastContentCell && continuationContentCell) {
    lastContentCell.insertAdjacentHTML('beforeend', continuationContentCell.innerHTML);
  }
  continuationRow.remove();
  _walkTextNodes(lastRow, false);
  return pendingRows.innerHTML;
}

// 行番号付きコード表への追記。ソース表示のテキスト種別・コード種別('code')と、
// CSV/TSV のソース表示('csv-source')がここへ来る。前者と後者は 1 行の
// 組み立て方だけが違う(CSV は列ごとのレインボー着色)。
function appendCodeChunk(
  diagramWrap: HTMLElement,
  text: string,
  lang: string | undefined,
  highlightContext: string,
  isCsvSource: boolean,
): boolean {
  var codeEl = diagramWrap.querySelector('pre code');
  if (!codeEl) {
    return false;
  }
  var inner = isCsvSource
    ? csvSourceInnerHtml(text, lang || ',')
    : codeChunkInnerHtml(hljs, text, lang, highlightContext);
  var codeTable = codeEl.querySelector<HTMLTableElement>('table.code-table');
  if (!codeTable) {
    codeEl.insertAdjacentHTML('beforeend', inner);
    _annotatePathRefs();
    return true;
  }
  var endedWithNewline = _mmdChunkTail.endedWithNewline();
  var startLine = codeTable.rows.length + (endedWithNewline ? 1 : 0);
  var rowsHtml = buildLineNumberRows(inner, startLine, _mmdViewOptions.lineNumbers());
  if (!endedWithNewline && codeTable.rows.length > 0) {
    rowsHtml = joinContinuationRow(codeTable, rowsHtml);
  }
  var firstNewRow = codeTable.rows.length;
  codeTable.insertAdjacentHTML('beforeend', rowsHtml);
  for (var i = firstNewRow; i < codeTable.rows.length; i++) {
    _walkTextNodes(codeTable.rows[i]!, false);
  }
  return true;
}

// 追加読み込みされたチャンクを既存 DOM に追記する(Swift の ViewerBridge から呼ばれる)。
// HTML 組み立ては純粋関数(csvRowsHtml / buildLineNumberRows / codeChunkInnerHtml)に
// 委ね、ここでは DOM 挿入のみ行う。通常の追記では新しい範囲だけを _walkTextNodes で
// 処理し、読み込み済み本文の量に比例する再走査を避ける。
//
// `type` は render() と同じ呼び出し形(ViewerBridge.contentCallScript)で届くだけで、
// **追記先の分岐には使わない**。同じ type でも表示モードや差分の有無で DOM の形は
// 変わるため、type から推し直すと render 側の判定と食い違う(TASK-414)。
// 分岐は _mmdDocument.shape()(render が実際に描いた形)だけを見ること。
// lang を省略可能にしている理由は render と同じ(Swift が第 3 引数を省略して呼ぶ)。
function appendChunk(text: string, type: string, lang?: string): void {
  // 空チャンク(チャンク読込エラー時のセンチネル)は追記する内容がない。
  // buildLineNumberRows('') は初回描画(空ファイル1行目)用に空行1つを返す契約のため、
  // ここで弾かないと既存テーブルの末尾に幻の空行が増えてしまう。
  if (!text) {
    return;
  }
  var diagramWrap = document.getElementById('diagram-wrap');
  if (!diagramWrap) {
    return;
  }
  // 直前チャンクが改行で終わっている(=行境界で分割された)場合のみ、
  // ブロックコメント等の継続を hljs に再構築させるための前方文脈を取り出す。
  // 強制分割(行途中)の継続は既存の行結合ロジックが別途処理する。
  var previousContent = _mmdDocument.content();
  var highlightContext =
    _mmdChunkTail.endedWithNewline() && previousContent
      ? lastLines(previousContent, CODE_CHUNK_CONTEXT_LINES)
      : '';
  _mmdDocument.append(text);
  // 追記戦略は「直前の render() が何を描いたか」だけで決める。type や表示モードから
  // 推し直すと render 側と別々に判定が育ち、ソース表示中の Markdown 追記が
  // 描画済み HTML として挟まる形の食い違いになる(TASK-414)。
  //
  // 差分テーブルが画面に出ている間は DOM へ追記しない。通常のソース行
  // (1 本ガター)を混ぜると桁がずれ、行番号の基準も狂う。蓄積は上の
  // _mmdDocument.append で済んでいるため、差分を解除した時点の全体再描画で
  // 追記分もそろって出る。
  if (_mmdDocument.shape() === 'diff') {
    return;
  }
  var shape = _mmdDocument.shape();
  var appended =
    shape === 'markdown'
      ? appendMarkdownChunk(diagramWrap, text)
      : shape === 'csv-table'
        ? appendCsvChunk(diagramWrap, text, lang)
        : appendCodeChunk(diagramWrap, text, lang, highlightContext, shape === 'csv-source');
  if (!appended) {
    return;
  }
  _mmdChunkTail.record(text);
  // 追加分のパス参照も解決する。上の各分岐(_annotatePathRefs / _walkTextNodes)が
  // 生成した未分類の参照だけが対象になるため、ここ 1 箇所で全分岐をまかなえる。
  _mmdResolveReferences();
  _mmdJump.refresh(_mmdFindRefreshAfterRender());
  _mmdLineReveal.afterAppend();
}

export { renderShape, render, appendChunk, _mmdRerenderCurrent, _mmdInitCsvNumberFormat };
