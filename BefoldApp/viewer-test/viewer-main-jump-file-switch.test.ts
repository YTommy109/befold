// 文書内ジャンプのバーを開いたまま別ファイルへ切り替えたときの着地。
import { describe, expect, test } from '@jest/globals';

import { loadViewerMain } from './support/viewerMainHarness.js';
import type { LoadedViewer } from './support/viewerMainHarness.js';

const count = (document: Document) => document.getElementById('mmd-jump-count')!.textContent;

const DIFF = [
  'diff --git a/a.txt b/a.txt',
  '--- a/a.txt',
  '+++ b/a.txt',
  '@@ -1,4 +1,4 @@',
  ' one',
  '-two',
  '+TWO',
  ' three',
  '-four',
  '+FOUR',
  '',
].join('\n');

async function renderDiffFile(loaded: LoadedViewer, path: string) {
  loaded.main._mmdDocPath.setPending(path);
  loaded.main._mmdScroll.setRestore(0);
  loaded.main._mmdViewOptions.setDiff(DIFF);
  await loaded.main.render('dummy', 'plaintext');
}

// 復元位置の代入（scrollTop）と現在位置へのスクロール（scrollIntoView）を
// 起きた順に記録する。jsdom にはレイアウトが無いので、順序で測るしかない。
// 「呼ばれたか」だけを見ると、後の復元で上書きされる実装でも通ってしまう。
function trackScrolls(loaded: LoadedViewer): string[] {
  const events: string[] = [];
  loaded.window.Element.prototype.scrollIntoView = function (this: HTMLElement) {
    events.push('reveal:' + (this.dataset.diffBlock ?? ''));
  };
  Object.defineProperty(loaded.window.Element.prototype, 'scrollTop', {
    configurable: true,
    get: () => 0,
    set: () => {
      events.push('restore');
    },
  });
  return events;
}

async function openOnSecondBlock() {
  const loaded = loadViewerMain({});
  loaded.main._mmdViewOptions.setMode('source');
  await renderDiffFile(loaded, '/a.txt');
  loaded.main._mmdOpenJump('changeBlock');
  loaded.main._mmdJumpNextIfOpen();
  expect(count(loaded.document)).toBe('2/2');
  return loaded;
}

// バーを開いたままサイドバーで別ファイルへ移ったとき。Swift は文書パスの予告・
// 復元位置の予告・render を順に送る（ViewerScriptDispatcher.applyRender）。
describe('別ファイルへの切り替え', () => {
  test('先頭の目印へ戻り、復元位置より後にそこへスクロールする', async () => {
    const loaded = await openOnSecondBlock();
    const events = trackScrolls(loaded);

    await renderDiffFile(loaded, '/b.txt');

    expect(count(loaded.document)).toBe('1/2');
    expect(events).toEqual(['restore', 'reveal:0']);
  });

  test('同じファイルの再描画では位置を保ち、スクロールしない', async () => {
    const loaded = await openOnSecondBlock();
    const events = trackScrolls(loaded);

    await renderDiffFile(loaded, '/a.txt');

    expect(count(loaded.document)).toBe('2/2');
    expect(events).toEqual(['restore']);
  });

  test('バーが閉じていればスクロールしない', async () => {
    const loaded = await openOnSecondBlock();
    loaded.main._mmdJump.close();
    const events = trackScrolls(loaded);

    await renderDiffFile(loaded, '/b.txt');

    expect(events).toEqual(['restore']);
  });

  // 切り替えの描画が着地する前に、同じパスの次の描画に追い越されても、
  // 着地した描画は前に着地した文書と比べるので切り替えとして扱う。
  test('切り替えの描画が追い越されても先頭へ着地する', async () => {
    const loaded = await openOnSecondBlock();
    const events = trackScrolls(loaded);

    loaded.main._mmdDocPath.setPending('/b.txt');
    loaded.main._mmdViewOptions.setDiff(DIFF);
    const superseded = loaded.main.render('dummy', 'plaintext');
    await renderDiffFile(loaded, '/b.txt');
    await superseded;

    expect(count(loaded.document)).toBe('1/2');
    expect(events.at(-1)).toBe('reveal:0');
  });
});
