// render() と appendChunk() が共有する「描く形」の判定。DOM に触れない純粋な判定だけを置く。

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

export { renderShape };
