// Markdown 先頭の YAML フロントマター(TASK-935)。本文の水平線・段落・Setext 見出しに
// ならず、閉じた折りたたみの中の YAML コードブロックとして描かれることを、実際の描画経路(render / appendChunk /
// レンダリング差分)で確かめる。
import { describe, expect, test } from '@jest/globals';

import { buildMarkdownDiffHtml, markdownRenderer } from '../viewer-src/main.js';
import { loadViewerMain } from './support/viewerMainHarness.js';

const FRONT_MATTER = '---\ntitle: 例\n# YAML のコメント\n\ntags: [a]\n---\n';

async function rendered(content: string): Promise<HTMLElement> {
  const { document, main } = loadViewerMain();
  await main.render(content, 'md');
  return document.getElementById('diagram-wrap')!;
}

// 本文側のブロックの並び(タグ名)。
function blockTags(wrap: HTMLElement): string[] {
  return Array.from(wrap.children, (el) => el.tagName.toLowerCase());
}

describe('フロントマター', () => {
  test('先頭の --- から閉じの --- までが、閉じた折りたたみの中の YAML コードブロックになる', async () => {
    const wrap = await rendered(FRONT_MATTER + '\n# 本文\n');
    expect(blockTags(wrap)).toEqual(['details', 'h1']);
    const details = wrap.querySelector('details')!;
    expect(details.open).toBe(false);
    expect(details.querySelector('summary')!.textContent).toBe('Front Matter');
    const code = details.querySelector('pre code')!;
    expect(code.className).toContain('language-yaml');
    expect(code.textContent).toBe('title: 例\n# YAML のコメント\n\ntags: [a]\n');
    expect(wrap.querySelector('hr, h2')).toBeNull();
  });

  test('閉じの --- が無ければ従来どおり水平線と段落になる', async () => {
    expect(blockTags(await rendered('---\ntitle: 例\n'))).toEqual(['hr', 'p']);
  });

  test('先頭以外の --- は従来どおり水平線と Setext 見出しになる', async () => {
    expect(blockTags(await rendered('本文\n\n---\n\ntitle\n---\n'))).toEqual(['p', 'hr', 'h2']);
  });

  test('インデントした --- や引用の中の --- はフロントマターとみなさない', async () => {
    expect(blockTags(await rendered(' ---\na\n---\n'))).not.toContain('details');
    expect(blockTags(await rendered('> ---\n> a\n> ---\n'))).toEqual(['blockquote']);
  });

  test('続きのチャンクの先頭にある --- はフロントマターとみなさない', async () => {
    const { document, main } = loadViewerMain();
    await main.render('# 本文\n\n', 'md');
    main.appendChunk('---\n\nsection\n---\n', 'md');
    expect(blockTags(document.getElementById('diagram-wrap')!)).toEqual(['h1', 'hr', 'h2']);
  });

  test('本文の YAML フェンスは折りたたまない', async () => {
    expect(blockTags(await rendered('```yaml\na: 1\n```\n'))).toEqual(['pre']);
  });

  test('後続ブロックのソース行の対応(token.map)はずれない', () => {
    const tokens = markdownRenderer().parse(FRONT_MATTER + '\n# 本文\n', {});
    expect(tokens[0]!.map).toEqual([0, 6]);
    expect(tokens.find((t) => t.type === 'heading_open')!.map).toEqual([7, 8]);
  });

  test('レンダリング差分でフロントマターの変更が YAML ブロックとして現れる', () => {
    const diff = [
      'diff --git a/n.md b/n.md',
      '--- a/n.md',
      '+++ b/n.md',
      '@@ -1,5 +1,5 @@',
      ' ---',
      '-title: old',
      '+title: new',
      ' ---',
      ' ',
      ' # 本文',
      '',
    ].join('\n');
    const doc = new DOMParser().parseFromString(buildMarkdownDiffHtml(diff)!, 'text/html');
    const blocks = Array.from(doc.querySelectorAll('.md-diff-block'), (el) => [
      el.className,
      el.querySelector('details pre code')?.textContent,
    ]);
    expect(blocks).toEqual([
      ['md-diff-block diff-del', 'title: old\n'],
      ['md-diff-block diff-add', 'title: new\n'],
    ]);
    expect(doc.querySelector('h1')!.textContent).toBe('本文');
  });
});

describe('フロントマターの中の検索', () => {
  test('現在の一致が閉じた折りたたみの中にあれば開く', async () => {
    const { document, window, main } = loadViewerMain();
    await main.render(FRONT_MATTER + '\n# 本文\n', 'md');
    const details = document.querySelector('details')!;
    main._mmdOpenFind();
    const input = document.getElementById('mmd-find-input') as HTMLInputElement;
    input.value = 'tags';
    input.dispatchEvent(new window.Event('input'));
    expect(details.open).toBe(true);
  });
});
