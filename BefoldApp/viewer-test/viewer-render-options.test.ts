// render() の第 4 引数(表示オプションのスナップショット)の受け取り方のテスト(TASK-946.3)。
// Swift は描画のたびに全項目を送る。ここでは「送られた値だけで描く形が決まる」ことと、
// 「内部再描画(第 4 引数なし)はいまの状態を変えない」ことを確かめる。
import { describe, expect, test } from '@jest/globals';

import { loadViewerMain } from './support/viewerMainHarness.js';

const NOT_TRUNCATED = { isTruncated: false, lineCount: 0, failed: false };

function options(overrides: Partial<ViewerRenderOptions> = {}): ViewerRenderOptions {
  return {
    mode: 'rendered',
    lineNumbers: false,
    diffLayout: 'inline',
    truncation: NOT_TRUNCATED,
    ...overrides,
  };
}

const DIFF = [
  'diff --git a/a.txt b/a.txt',
  '--- a/a.txt',
  '+++ b/a.txt',
  '@@ -1,1 +1,1 @@',
  '-old',
  '+new',
  '',
].join('\n');

describe('render の表示オプション', () => {
  test('モードと差分はオプションの値で決まり、省いた差分は解除になる', async () => {
    const { main } = loadViewerMain({});

    await main.render('new\n', 'md', null, options({ mode: 'source', diff: DIFF }));
    expect(main._mmdDocument.shape()).toBe('diff');

    await main.render('new\n', 'md', null, options({ mode: 'source' }));
    expect(main._mmdDocument.shape()).toBe('code');

    await main.render('# a\n', 'md', null, options());
    expect(main._mmdDocument.shape()).toBe('markdown');
  });

  test('文書パスはオプションで採用し、内部再描画では変えない', async () => {
    const { main } = loadViewerMain({});

    await main.render('# a\n', 'md', null, options({ docPath: '/tmp/a.md' }));
    expect(main._mmdDocPath.current()).toBe('/tmp/a.md');

    await main.render('# a\n', 'md');
    expect(main._mmdDocPath.current()).toBe('/tmp/a.md');

    await main.render('# a\n', 'md', null, options());
    expect(main._mmdDocPath.current()).toBeNull();
  });

  test('読み込み状態は前回と同じなら描画で反映し直さない', async () => {
    const { document, main } = loadViewerMain({});
    const banner = document.getElementById('mmd-truncated-banner')!;
    const truncated = { isTruncated: true, lineCount: 10, failed: false };

    await main.render('a\n', 'md', null, options({ truncation: truncated }));
    expect(banner.style.display).toBe('flex');

    // 反映し直したかを見るため、バナーを手で隠しておく。
    banner.style.display = 'none';
    await main.render('a\n', 'md', null, options({ truncation: truncated }));
    expect(banner.style.display).toBe('none');

    await main.render('a\n', 'md', null, options({ truncation: NOT_TRUNCATED }));
    await main.render('a\n', 'md', null, options({ truncation: truncated }));
    expect(banner.style.display).toBe('flex');
  });

  test('空の追記でも読み込み状態は反映する', async () => {
    const { document, main } = loadViewerMain({});
    await main.render(
      'a\n',
      'md',
      null,
      options({ truncation: { isTruncated: true, lineCount: 1, failed: false } }),
    );

    main.appendChunk('', 'md', null, { isTruncated: true, lineCount: 1, failed: true });

    expect(document.getElementById('mmd-load-more-btn')!.style.display).toBe('none');
    expect(document.getElementById('mmd-truncated-text')!.textContent).toContain('Failed');
  });
});
