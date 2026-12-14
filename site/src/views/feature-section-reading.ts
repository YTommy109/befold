import { CODE_EXTENSIONS, SIZE_LIMITS_MB } from '../lib/file-types'
import type { FeatureSection } from './feature-sections'

/**
 * 詳細ページの「読む」の節。ファイルの種類ごとに、どう描画して何ができるかを書く。
 *
 * 節の中で最も長いので、ほかの節（`feature-sections.ts`）とは別のモジュールに置く。
 * 書き方の制約（ショートカットと拡張子の突き合わせ）は `FEATURE_SECTIONS` の doc を参照。
 */
export const READING_SECTION: FeatureSection = {
  heading: { ja: '読む', en: 'Reading' },
  items: [
    {
      ja: [
        'Markdown',
        'GitHub と同じ見た目で描画し、コードブロックはシンタックスハイライト付きで表示する。言語に mermaid を指定したコードブロックは図として描く。先頭の --- で囲んだ YAML フロントマターは本文に混ぜず、閉じた折りたたみ「フロントマター」の中に表示する（検索の一致が中にあれば自動で開く）',
      ],
      en: [
        'Markdown',
        'Rendered with the same look as GitHub, with syntax-highlighted code blocks; a code block tagged mermaid is drawn as a diagram. YAML front matter between the leading --- lines is kept out of the body and shown in a collapsed “Front Matter” disclosure, which opens on its own when a search match is inside',
      ],
    },
    {
      ja: [
        'Mermaid',
        'フローチャート・シーケンス図・クラス図・ER 図・状態遷移図・ガント図などを、Markdown に埋め込まれたものも単独のファイルも図として描画する',
      ],
      en: [
        'Mermaid',
        'Flowcharts, sequence, class, ER, state and Gantt diagrams are drawn as diagrams, whether they sit in their own file or inside Markdown',
      ],
    },
    {
      ja: [
        'CSV / TSV の表',
        '表として整形し、列幅は内容に合わせて決まる。列の境界をドラッグして幅を変えたり、内容に合わせて自動フィットしたりでき、リサイズのハンドルは Tab キーでも選べる。手で変えた幅はファイルを保存しても保たれる。幅の広い表では横スクロールバーがウィンドウの下端に表示され続け、切り取ったセルには省略記号が付く（数値の桁は欠けない）。数値は右寄せで、桁区切りと負数の表記は設定で選べる。切り取られたセルの中の検索ヒットも見え、印刷と PDF への保存では列を省略せずに出力する',
      ],
      en: [
        'CSV / TSV Tables',
        'Laid out as a table with column widths fitted to the content. Drag a column border to resize it or auto-fit it to its content; the resize handles can be reached with Tab too, and widths you set survive saving the file. Wide tables keep a horizontal scrollbar pinned to the bottom of the window, and clipped cells end in an ellipsis without ever cutting digits off a number. Numbers are right-aligned, with digit grouping and the negative-number style set in Settings. Search hits inside clipped cells stay visible, and printing or saving as PDF outputs every column in full',
      ],
      images: [
        {
          src: '/images/screenshot-15.png',
          alt: {
            ja: '列の多い CSV を befold で表示したところ。長いメモの列は省略記号で切られ、ウィンドウの下端に横スクロールバーが出ている',
            en: 'A CSV with many columns in befold. The long notes column is clipped with an ellipsis, and a horizontal scrollbar sits at the bottom of the window',
          },
        },
      ],
    },
    {
      ja: [
        'PDF',
        'ページを連続してスクロール表示する。⌘F で文書内を検索でき、一致した語がすべて強調され、件数の表示・前後への移動・大文字小文字の区別の切り替えに対応する。ページ番号の表示欄に番号を入力するとそのページへ移る。PDF 自身が指定したページの向き（スキャナの出力に多い）も守る',
      ],
      en: [
        'PDF',
        'Pages scroll continuously. ⌘F searches the document, highlighting every match with a match count, previous/next navigation and a case-sensitivity toggle. Type a number into the page indicator to jump to that page. Page rotation set by the PDF itself — common in scanner output — is honored',
      ],
    },
    {
      ja: [
        'ソースコードと XML',
        `ソースコード（${CODE_EXTENSIONS.length} 種類の拡張子）はシンタックスハイライト付きで表示し、⌘L で行番号を出せる。フォントの種類と大きさは設定で変えられる。XML はスタイルシートが見つかれば XSLT で変換した結果を（${SIZE_LIMITS_MB.xmlTransform}MB まで）、無ければソースを表示する`,
      ],
      en: [
        'Source Code & XML',
        `Source code (${CODE_EXTENSIONS.length} file extensions) is syntax-highlighted, with line numbers via ⌘L; the font family and size are set in Settings. XML is shown transformed through XSLT when a stylesheet is found (up to ${SIZE_LIMITS_MB.xmlTransform}MB), and as source otherwise`,
      ],
    },
    {
      ja: [
        'レンダリング / ソースの切替',
        '⌘1 でレンダリング表示、⌘2 でソース表示に切り替え、⌘U で両者を往復する。ツールバーでは [レンダリング | ソース] のセグメントで選ぶ',
      ],
      en: [
        'Rendered / Source',
        '⌘1 shows the rendered view, ⌘2 the source, and ⌘U flips between them. The toolbar offers the same choice as a [Rendered | Source] segment',
      ],
    },
    {
      ja: [
        'ライブリロード',
        '外部のエディタや AI がファイルを書き換えると、約 200 ミリ秒待って最新の内容に描き直す。保存時に作り直されるファイルや、リネーム・移動にも追従する',
      ],
      en: [
        'Live Reload',
        'When an editor or an AI rewrites the file, the view repaints after a short wait of about 200 ms — including files recreated on save, renames and moves',
      ],
    },
    {
      ja: [
        '大きなファイル',
        `Markdown・CSV/TSV・XML・ソースコードは先頭から分割して読み込むので、最大 ${SIZE_LIMITS_MB.chunkable}MB のファイルも待たされずに開ける。続きは「続きを読み込む」で読み込む`,
      ],
      en: [
        'Large Files',
        `Markdown, CSV/TSV, XML and source code are read and drawn from the top in chunks, so files up to ${SIZE_LIMITS_MB.chunkable}MB open without a wait. Pull in the rest with “Load More”`,
      ],
    },
    {
      ja: [
        'ページ内検索',
        '⌘F で検索バーを開き、⌘G / ⇧⌘G で一致を前後に移動する。正規表現・大文字小文字の区別・単語単位に対応し、Markdown・ソース・差分・CSV/TSV のどの表示でも同じ方法でハイライトする',
      ],
      en: [
        'Find in Page',
        '⌘F opens the find bar and ⌘G / ⇧⌘G step through matches. Regex, case-sensitive and whole-word matching are supported, and matches are highlighted the same way in Markdown, source, diff and CSV/TSV views',
      ],
    },
    {
      ja: [
        '文書内ジャンプ',
        '⇧⌘F でジャンプバーを開き、Markdown では見出し、差分では変更箇所、ソースコードでは関数・型の定義（Swift・Python・JavaScript・TypeScript・Go・Rust・Java・Kotlin）を ⌘G / ⇧⌘G で順に移動する',
      ],
      en: [
        'Jump Within a Document',
        '⇧⌘F opens the jump bar; ⌘G / ⇧⌘G then step through Markdown headings, diff hunks, or function and type definitions in source code (Swift, Python, JavaScript, TypeScript, Go, Rust, Java and Kotlin)',
      ],
    },
    {
      ja: [
        'ズーム・ダークモード・文字コード',
        '⌘+ / ⌘- / ⌘0 でズームし、ズーム率はファイルごとに記憶する。macOS のダークモードに自動で追従する。文字コードは UTF-8/16/32・Shift_JIS・EUC-JP を自動判別する',
      ],
      en: [
        'Zoom, Dark Mode & Encodings',
        'Zoom with ⌘+ / ⌘- / ⌘0; the zoom level is remembered per file. Dark mode follows macOS automatically, and UTF-8/16/32, Shift_JIS and EUC-JP are detected automatically',
      ],
    },
  ],
}
