// jsdom の getComputedStyle は詳細度を見ず記述順だけで勝者を決め、jsdom の CSS
// パーサは style.css 全体を読めない（どちらも実測）。そこでトップレベルの規則を
// ここで切り出し、要素への一致だけを jsdom の matches に任せて、詳細度 → 記述順の
// カスケードを評価する。@ 規則（@media など）の中身は見ない。詳細度は ID・
// クラス/擬似クラス/属性・型の個数で近似する（該当規則の単純なセレクタには十分）。
function topLevelRules(styleText: string): { selector: string; body: string }[] {
  const text = styleText.replaceAll(/\/\*[\s\S]*?\*\//gu, '');
  const rules: { selector: string; body: string }[] = [];
  let depth = 0;
  let head = '';
  let body = '';
  for (const ch of text) {
    if (ch === '{') {
      depth += 1;
      if (depth === 1) {
        continue;
      }
    } else if (ch === '}') {
      depth -= 1;
      if (depth === 0) {
        rules.push({ selector: head.trim(), body });
        head = '';
        body = '';
        continue;
      }
    }
    if (depth === 0) {
      head += ch;
    } else {
      body += ch;
    }
  }
  return rules.filter((rule) => !rule.selector.startsWith('@'));
}

function specificity(sel: string): number {
  const ids = (sel.match(/#[\w-]+/gu) ?? []).length;
  const classes = (sel.match(/\.[\w-]+|:[\w-]+|\[/gu) ?? []).length;
  const types = (sel.replaceAll(/[#.:][\w-]+|\[[^\]]*\]/gu, '').match(/[a-z][\w-]*/giu) ?? [])
    .length;
  return ids * 10_000 + classes * 100 + types;
}

// el に対して property（正規表現の断片。例: 'max-width'、'background(?:-color)?'）を
// 宣言する規則のうち、カスケードで勝つものの値。どれも一致しなければ undefined。
export function cascadedValue(
  styleText: string,
  el: Element,
  property: string,
): string | undefined {
  const declaration = new RegExp(`(?:^|[;\\s])${property}:\\s*([^;]+);`, 'u');
  let best: { spec: number; value: string } | undefined = undefined;
  for (const rule of topLevelRules(styleText)) {
    const value = declaration.exec(rule.body)?.[1]?.trim();
    if (value === undefined) {
      continue;
    }
    for (const sel of rule.selector.split(',').map((part) => part.trim())) {
      // 疑似要素（::after・::highlight など）は要素そのものの値ではない。
      // jsdom は ::highlight を読めず例外を投げるので、matches の前に外す。
      if (sel.includes('::') || !el.matches(sel)) {
        continue;
      }
      const spec = specificity(sel);
      if (best === undefined || spec >= best.spec) {
        best = { spec, value };
      }
    }
  }
  return best?.value;
}
