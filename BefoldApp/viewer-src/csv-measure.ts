// CSV/TSV の列幅を決めるための実測の道具。セルを不可視の表へ写して実際の表示幅を測る。
// 幅の状態（どの列が何 px か）は持たず、それは csv-resize.ts が持つ。

// 測定表へ入れるセルの上限（ヘッダー除く）。全行を入れると行数に比例して遅くなる
// （実測 TASK-668: 10,000 行で約 0.3 秒、50,000 行で約 1.5 秒）。
var FIT_SAMPLE = 200;

// 表示上の長さの目安（全角は 2）。最長の行を選ぶための順位づけにだけ使い、
// 幅そのものは下で DOM に測らせる。
function displayLength(text: string): number {
  var longest = 0;
  for (var line of text.split('\n')) {
    var length = 0;
    for (var ch of line) length += ch.codePointAt(0)! >= 0x2e80 ? 2 : 1;
    longest = Math.max(longest, length);
  }
  return longest;
}

// 長さの上位 FIT_SAMPLE 個（とヘッダー）だけを測る。順位は文字数の近似なので、
// 比例幅フォントで僅差の行が漏れても、差は上位に入った行との僅差に収まる。
function fitCandidates(table: HTMLTableElement, index: number): HTMLTableCellElement[] {
  var cells: HTMLTableCellElement[] = [];
  for (var row of table.rows) {
    var cell = row.cells[index];
    if (cell) cells.push(cell);
  }
  if (cells.length <= FIT_SAMPLE + 1) return cells;
  var [header, ...body] = cells;
  var ranked = body.map((candidate) => ({
    cell: candidate,
    length: displayLength(candidate.textContent ?? ''),
  }));
  ranked.sort((a, b) => b.length - a.length);
  return [header!, ...ranked.slice(0, FIT_SAMPLE).map((entry) => entry.cell)];
}

// 実測用の不可視の表。セルを同じ CSS の下で折り返さず測る。WebKit の font shorthand や
// tabular-nums を canvas に転写せず、実際の書式と明示的改行をそのまま使う。
function createProbe(table: HTMLTableElement): HTMLTableElement | null {
  const probe = table.cloneNode(false);
  if (!(probe instanceof HTMLTableElement)) return null;
  probe.classList.remove('csv-sized');
  probe.setAttribute('aria-hidden', 'true');
  probe.style.cssText =
    'position:absolute;visibility:hidden;display:table;table-layout:auto;width:max-content;padding-right:0;pointer-events:none';
  return probe;
}

function copyForMeasurement(cell: HTMLTableCellElement): HTMLTableCellElement | null {
  const copy = cell.cloneNode(true);
  if (!(copy instanceof HTMLTableCellElement)) return null;
  copy.querySelector('.csv-resize-handle')?.remove();
  copy.style.whiteSpace = 'pre';
  return copy;
}

// 表が横スクロールなしで使える幅。.csv-scroll の右端の余白は表の幅に含めない。
function tableContentWidth(table: HTMLTableElement): number {
  var scroller = table.parentElement!;
  var style = getComputedStyle(scroller);
  return scroller.clientWidth - pixels(style.paddingLeft) - pixels(style.paddingRight);
}

function pixels(value: string): number {
  return Number(value.replace('px', ''));
}

export { FIT_SAMPLE, fitCandidates, createProbe, copyForMeasurement, tableContentWidth };
