// Markdown のレンダリング表示に git 差分を重ねる(TASK-483.4)。
// 設計: docs/superpowers/specs/2026-11-21-rendered-markdown-diff-design.md
//
// 旧版・新版をそれぞれ markdown-it で parse し、トップレベルのブロックを単位にして
// token.map(ソース行の範囲)で差分の行を引き当てる。削除ブロックも描いて削除色を付け、
// 追加ブロックとともに文書順に並べる(並べ替えは CSV と共通の orderDiffUnits)。

import { orderDiffUnits, wholeFileDiffSides } from './diff-units.js';
import type { DiffUnit } from './diff-units.js';
import { wordDiffRanges } from './diff-words.js';
import type { WordRange } from './diff-words.js';
import { markdownRenderer, sanitizeRenderedHtml } from './markdown.js';
import { DOMPurify } from './vendor.js';

type MarkdownTokens = ReturnType<ReturnType<typeof markdownRenderer>['parse']>;

/// 1 版分の parse 結果。blocks[i] はトップレベルのブロック i のトークン範囲 [start, end)。
interface ParsedSide {
  tokens: MarkdownTokens;
  env: object;
  blocks: [number, number][];
  ranges: [number, number][];
}

// 生 HTML のタグの開きと閉じの差(開き − 閉じ)。空要素(<br> など)と自己終了タグは数えない。
// コメント(<!-- -->)は先頭が英字でないので一致しない。
var VOID_ELEMENTS = new Set([
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'source',
  'track',
  'wbr',
]);
var HTML_TAG = /<(\/?)([A-Za-z][\w-]*)\b[^>]*?(\/?)>/gu;

function htmlDepthDelta(html: string): number {
  var delta = 0;
  for (var match of html.matchAll(HTML_TAG)) {
    if (match[3] === '/' || VOID_ELEMENTS.has(match[2]!.toLowerCase())) continue;
    delta += match[1] === '/' ? -1 : 1;
  }
  return delta;
}

// トップレベル(level 0)の開きトークンから、対応する閉じトークンまでを 1 ブロックにする。
// fence・hr・html_block のように開閉を持たないブロックはトークン 1 つで 1 ブロック。
// map を持たないトークン(ソース行に対応しない)はブロックにしない。
//
// 生 HTML の開きと閉じが別ブロックにある場合(<details> … </details>、
// <div align="center"> … </div>)は、閉じるまでのブロックを 1 単位にまとめる。
// 開きタグだけのブロックを差分の <div> で包むと、包みの </div> の位置で中の要素まで
// 閉じられ、通常の表示(⌘1)と入れ子が変わるため。
function parseSide(text: string): ParsedSide {
  var env = {};
  var tokens = markdownRenderer().parse(text, env);
  var blocks: [number, number][] = [];
  var ranges: [number, number][] = [];
  var openHtml = 0;
  var i = 0;
  while (i < tokens.length) {
    var start = i;
    var depth = 0;
    do {
      depth += tokens[i]!.nesting;
      i++;
    } while (depth > 0 && i < tokens.length);
    var map = tokens[start]!.map;
    if (!map) continue;
    var last = blocks.length - 1;
    if (openHtml > 0 && last >= 0) {
      blocks[last]![1] = i;
      ranges[last]![1] = map[1];
    } else {
      blocks.push([start, i]);
      ranges.push([map[0], map[1]]);
    }
    for (var t = start; t < i; t++) {
      if (tokens[t]!.type === 'html_block') openHtml += htmlDepthDelta(tokens[t]!.content);
    }
    openHtml = Math.max(openHtml, 0);
  }
  return { tokens: tokens, env: env, blocks: blocks, ranges: ranges };
}

function renderBlock(side: ParsedSide, index: number): string {
  var md = markdownRenderer();
  var block = side.blocks[index]!;
  return md.renderer.render(side.tokens.slice(block[0], block[1]), md.options, side.env);
}

// ブロックの種類。開きトークンの type と tag(paragraph_open/p、heading_open/h2、fence/code)。
function blockKind(side: ParsedSide, index: number): string {
  var open = side.tokens[side.blocks[index]![0]]!;
  return open.type + '/' + open.tag;
}

// 語を比べる削除・追加の対を決める。キーは削除単位・追加単位の並び順(units の添字)。
//
// 対にするのは、同じ変更箇所(unit.block)の削除と追加の数が等しく、順に並べた同じ位置どうしが
// 同じ種類のブロックであるものだけ。数が違う変更箇所(段落の分割・結合、片側だけの追加・削除)は
// どれがどれの書き換えかが決まらないので、強調を出さず従来の色分けだけにする。
function pairChangedUnits(
  units: DiffUnit[],
  oldSide: ParsedSide,
  newSide: ParsedSide,
): Map<number, number> {
  var groups = new Map<number, { del: number[]; add: number[] }>();
  units.forEach(function (unit, i) {
    if (unit.block === null) return;
    var group = groups.get(unit.block) ?? { del: [], add: [] };
    (unit.type === 'del' ? group.del : group.add).push(i);
    groups.set(unit.block, group);
  });
  var pairs = new Map<number, number>();
  groups.forEach(function (group) {
    if (group.del.length !== group.add.length) return;
    var sameKinds = group.del.every(function (d, k) {
      return (
        blockKind(oldSide, units[d]!.index) === blockKind(newSide, units[group.add[k]!]!.index)
      );
    });
    if (!sameKinds) return;
    group.del.forEach(function (d, k) {
      pairs.set(d, group.add[k]!);
      pairs.set(group.add[k]!, d);
    });
  });
  return pairs;
}

// 描画した 1 ブロック分の HTML を、切り離した文書の body として持つ。
function parseBody(html: string): HTMLElement {
  return new DOMParser().parseFromString(html, 'text/html').body;
}

// 文書順のテキストノード。連結すると描画後のテキスト(textContent)になる。
function textNodes(node: Node, out: ChildNode[] = []): ChildNode[] {
  node.childNodes.forEach(function (child) {
    if (child.nodeType === child.TEXT_NODE) out.push(child);
    else textNodes(child, out);
  });
  return out;
}

// テキスト全体での文字範囲を、テキストノードごとに span.diff-word で包む。
// 包むのはテキストノードの中だけなので、strong / a などの要素をまたぐ span は作らない
// (入れ子も、検索やコピーが見る textContent も変わらない)。
function markRanges(root: HTMLElement, ranges: WordRange[]): void {
  var doc = root.ownerDocument;
  var offset = 0;
  textNodes(root).forEach(function (node) {
    var start = offset;
    var text = node.textContent ?? '';
    offset += text.length;
    var parts: Node[] = [];
    var at = 0;
    ranges.forEach(function (range) {
      var from = Math.max(range.start - start, at);
      var to = Math.min(range.end - start, text.length);
      if (from >= to) return;
      if (from > at) parts.push(doc.createTextNode(text.slice(at, from)));
      var span = doc.createElement('span');
      span.className = 'diff-word';
      span.textContent = text.slice(from, to);
      parts.push(span);
      at = to;
    });
    if (parts.length === 0) return;
    if (at < text.length) parts.push(doc.createTextNode(text.slice(at)));
    node.replaceWith(...parts);
  });
}

// 削除単位の中の id / name を外す。ページ内リンク(getElementById / [name=…])と
// 見出しジャンプが、先に並ぶ削除側の写しではなく新版を指すようにするため。
// 生 HTML の id も対象にするので、描いた HTML の上で外す。単位は生 HTML の開閉が
// 揃うようにまとめてあるので、単位ごとに解析しても入れ子は変わらない。
function removeAnchors(body: HTMLElement): void {
  body.querySelectorAll('[id], [name]').forEach(function (el) {
    el.removeAttribute('id');
    el.removeAttribute('name');
  });
}

// 強調の外に残るのが空白だけか。描画後のテキストにはブロックの前後や要素の間の改行が入り、
// それが共通部分として残るため、wordDiffRanges の「全体が強調」の判定だけでは足りない。
// 全体が変わったブロックに強調を出しても、ブロックの色分けと同じ見た目で情報が増えない。
function coversAllVisible(text: string, ranges: WordRange[]): boolean {
  var outside = '';
  var at = 0;
  ranges.forEach(function (range) {
    outside += text.slice(at, range.start);
    at = range.end;
  });
  outside += text.slice(at);
  return outside.trim() === '';
}

// 対にした削除・追加ブロックの、描画後のテキストで変わった語を強調する(TASK-958)。
// ソースの文字位置を DOM へ写すのではなく描画後のテキストどうしを比べるので、
// インライン記法(強調・リンク)で位置がずれない。リンク先だけ・書式だけの変更は
// テキストが同じなので強調が出ない。
//
// Mermaid の図は強調しない。mermaid.run が要素の中身を図の元のテキストとして読み直すため、
// span を差し込むと図が壊れる。
function markChangedWords(oldBody: HTMLElement, newBody: HTMLElement): void {
  if (oldBody.querySelector('.mermaid') || newBody.querySelector('.mermaid')) return;
  var oldText = oldBody.textContent;
  var newText = newBody.textContent;
  var ranges = wordDiffRanges(oldText, newText);
  if (
    ranges === null ||
    (coversAllVisible(oldText, ranges.old) && coversAllVisible(newText, ranges.new))
  )
    return;
  markRanges(oldBody, ranges.old);
  markRanges(newBody, ranges.new);
}

// 差分から Markdown の描画 HTML を組む。描けない差分では null を返し、
// 呼び出し側が通常のレンダリング表示へ落とす。
function buildMarkdownDiffHtml(diffText: string): string | null {
  var sides = wholeFileDiffSides(diffText);
  if (sides === null) {
    return null;
  }
  var oldSide = parseSide(sides.oldText);
  var newSide = parseSide(sides.newText);
  var units = orderDiffUnits(sides.lines, oldSide.ranges, newSide.ranges);
  var pairs = pairChangedUnits(units, oldSide, newSide);
  // 変更単位は切り離した文書の上で加工する(削除側の id 除去と、対の語の強調)。
  var bodies = new Map<number, HTMLElement>();
  units.forEach(function (unit, i) {
    if (unit.type === 'context') return;
    var body = parseBody(renderBlock(unit.side === 'old' ? oldSide : newSide, unit.index));
    if (unit.type === 'del') removeAnchors(body);
    bodies.set(i, body);
  });
  units.forEach(function (unit, i) {
    var partner = pairs.get(i);
    if (unit.type === 'del' && partner !== undefined)
      markChangedWords(bodies.get(i)!, bodies.get(partner)!);
  });
  var html = units
    .map(function (unit, i) {
      if (unit.type === 'context') {
        return renderBlock(newSide, unit.index);
      }
      return (
        '<div class="md-diff-block diff-' +
        unit.type +
        '" data-diff-block="' +
        unit.block +
        '">' +
        bodies.get(i)!.innerHTML +
        '</div>'
      );
    })
    .join('');
  // サニタイズは連結した全体に 1 回だけかける(通常の表示と同じ経路)。
  return sanitizeRenderedHtml(DOMPurify, html);
}

export { buildMarkdownDiffHtml };
