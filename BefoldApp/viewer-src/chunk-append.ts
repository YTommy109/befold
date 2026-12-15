// チャンク追記の形ごとの DOM 挿入(Markdown / CSV テーブル / 行番号付きコード表)。
// どれを使うかは render.ts の appendChunk が _mmdDocument.shape() で選ぶ。

import { buildLineNumberRows, codeChunkInnerHtml } from './code-html.js';
import { csvRowsHtml, csvSourceInnerHtml, parseCsv } from './csv-html.js';
import { installCsvResize } from './csv-resize.js';
import { _mmdChunkTail, _mmdCsvColumns } from './document-state.js';
import { markdownRenderer } from './markdown.js';
import { _mmdRunMermaid } from './mermaid.js';
import { _annotatePathRefs, _walkTextNodes } from './path-refs.js';
import { hljs } from './vendor.js';
import { _mmdViewOptions } from './view-options.js';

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

export { appendMarkdownChunk, appendCsvChunk, appendCodeChunk };
