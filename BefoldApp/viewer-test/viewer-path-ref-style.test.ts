import * as fs from 'node:fs';
import * as path from 'node:path';

import { describe, expect, test } from '@jest/globals';

import { cascadedValue } from './support/cssCascade.js';

const css = fs.readFileSync(
  path.join(__dirname, '..', 'BefoldKit', 'Resources', 'style.css'),
  'utf8',
);

function decoration(refClass: string, bodyClass = ''): string | undefined {
  const doc = new DOMParser().parseFromString(
    `<body class="${bodyClass}"><pre><code><span class="hljs-comment">` +
      `<span id="ref" class="befold-path-ref ${refClass}">docs/a.md</span></span></code></pre></body>`,
    'text/html',
  );
  return cascadedValue(css, doc.querySelector('#ref')!, 'text-decoration');
}

// 下線は「クリックすれば開ける」の印なので、解決できたパスにだけ出す。
// 分類の無い状態は、参照を開けないホスト（QuickLook）での見え方にあたる。
describe('コード内のパス参照の下線', () => {
  test('解決済みは常に点線、cmd 押下中は実線', () => {
    expect(decoration('befold-link')).toBe('underline dotted');
    expect(decoration('befold-link', 'cmd-held')).toBe('underline');
  });

  for (const refClass of ['', 'befold-link-pending', 'befold-link-dead']) {
    test(`開けないパスには出さない: ${refClass || '分類なし'}`, () => {
      expect(decoration(refClass)).toBe('none');
      expect(decoration(refClass, 'cmd-held')).toBe('none');
    });
  }
});
