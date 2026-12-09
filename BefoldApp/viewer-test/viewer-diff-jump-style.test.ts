import * as fs from 'node:fs';
import * as path from 'node:path';

import { describe, expect, test } from '@jest/globals';

import { renderInlineDiffHtml, renderSideBySideDiffHtml } from '../viewer-src/main.js';
import { cascadedValue } from './support/cssCascade.js';

// 1 行の書き換えと、対になる削除行の無い追加 1 行。左右分割では 2 行目の左側が
// diff-empty になり、削除・追加・空の 3 種の地色がそろう。
const diff = [
  'diff --git a/a.txt b/a.txt',
  '--- a/a.txt',
  '+++ b/a.txt',
  '@@ -1 +1,2 @@',
  '-old',
  '+new',
  '+extra',
  '',
].join('\n');

const css = fs.readFileSync(
  path.join(__dirname, '..', 'BefoldKit', 'Resources', 'style.css'),
  'utf8',
);

// 変更箇所ジャンプの目印は各行の左端セルに付く（jump-providers.ts の leadingCell）。
// 左右分割ではそれが diff-del / diff-empty を持つ左ペインの td と同じ要素になり、
// 目印側の地色指定が差分の地色を消していた。
describe('変更箇所ジャンプの目印が差分の地色を消さない', () => {
  for (const [layout, render] of [
    ['インライン', renderInlineDiffHtml],
    ['左右分割', renderSideBySideDiffHtml],
  ] as const) {
    for (const mark of ['mmd-jump-target', 'mmd-jump-current']) {
      test(`${layout}・${mark}`, () => {
        const doc = new DOMParser().parseFromString(render(null, diff, 'txt', true), 'text/html');
        for (const row of Array.from(doc.querySelectorAll('[data-diff-block]'))) {
          row.firstElementChild?.classList.add(mark);
        }
        const tinted = Array.from(doc.querySelectorAll('.diff-add, .diff-del, .diff-empty'));
        expect(tinted.length).toBeGreaterThan(0);
        for (const el of tinted) {
          const kind = ['diff-add', 'diff-del', 'diff-empty'].find((c) => el.classList.contains(c));
          expect(cascadedValue(css, el, 'background(?:-color)?')).toBe(`var(--${kind}-bg)`);
        }
      });
    }
  }
});
