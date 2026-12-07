import type { FC } from 'hono/jsx'

import { CODE_EXTENSIONS } from '../lib/file-types'
import { navPagesFor, variantsOf, type FixedPage, type PageLang, type SitePage } from '../lib/pages'
import type { Page } from '../schema'
import { t, type Localized } from './i18n'

/**
 * LP と詳細ページで共有する定数・断片。
 *
 * ここが唯一の定義箇所で、各ページ側に同じものを置き直さない。複製すると
 * 一方だけ直した状態がテストを通ってしまうため、構造として 1 箇所に寄せる。
 */

export const REPO_URL = 'https://github.com/YTommy109/befold'

/**
 * ダウンロード導線のパス。**絶対 URL にしない**（ADR 0007 の決定 6）。
 *
 * `<a href="/download">` はブラウザが表示中の文書のオリジンに対して解決するため、
 * 相対パスにするだけで「いま開いているホストの /download」になる。配布サイトは
 * 独自ドメインと workers.dev の両方で応答し、staging も別ホストなので、正規
 * オリジンを固定すると staging の LP のダウンロードボタンが本番を指し、staging で
 * download 経路と `source:'lp'` の計測を確かめられなくなる。
 *
 * 絶対 URL が要る箇所（JSON-LD の downloadUrl）は、canonical・og:url・sitemap と
 * 同じくリクエスト origin から組む。
 *
 * **人がクリックするリンクにこの定数を直接使わない。`downloadHref()` を通すこと。**
 * 素の `/download` は `?ref=` を持たないため、どの面から押されたのかが記録に残らない
 * （TASK-549）。この定数をそのまま使ってよいのは、クリックされない機械向けメタデータ
 * （JSON-LD の `downloadUrl`）だけ。迂回した書き方は `test/public.test.ts` の
 * 「素の href="/download" が残っていない」検査が落とす。
 */
export const DOWNLOAD_PATH = '/download'

/**
 * ダウンロードが始まった面を表す `?ref=` の値。
 *
 * 論理ページ（`Page`）から**機械的に導く**。対応表を持たないので、記事やページを
 * 足したときに ref だけ書き忘れる形が作れない。
 *
 * 値の形は既にある `?ref=` の運用に合わせた短い識別子（`docs/index.html` の
 * `gh-pages`、README の `readme`）。パス形式（`/usecases/...`）にしないのは、
 * referrer 列に外部オリジンの絶対 URL が入るため、先頭スラッシュ付きの値だと
 * 目視で区別しづらくなるから。
 *
 * LP だけ `lp` と読み替える。`'/'` から素直に導くと空文字列になるうえ、
 * `source: 'lp'` という既存の呼び名と揃うため。
 */
export function downloadRef(from: Page): string {
  return from === '/' ? 'lp' : from.slice(1).replaceAll('/', '-')
}

/**
 * ダウンロード導線の href。**どの面から押されたかを引数で必ず受け取る。**
 *
 * デフォルト引数を置かないのは、リンクを足すときに ref の指定を省けなくするため。
 * 既定値があると渡し忘れがコンパイルエラーにならず、その面だけ計測から
 * 静かに落ちる（`?ref=` が無い download は referrer が null になり、
 * 集計の `WHERE referrer IS NOT NULL` で行ごと消える）。
 */
export function downloadHref(from: Page): string {
  return `${DOWNLOAD_PATH}?ref=${encodeURIComponent(downloadRef(from))}`
}

/** 動作要件。LP・詳細ページ・JSON-LD で同じ表記を使う。 */
export const REQUIRED_OS: Localized = {
  ja: 'macOS 14.2 (Sonoma) 以降',
  en: 'macOS 14.2 (Sonoma) or later',
}

/**
 * 言語切替に使っていた `localStorage` の掃除（TASK-496）。
 *
 * 言語は URL が持つようになったので `befold-lang` は読まなくなった。読み手を
 * 消すだけだと値はブラウザに残り続け、次に同名のキーを使ったときに誤って
 * 読まれる（`.claude/CLAUDE.md`「UserDefaults キーの廃止・改名」と同型の問題）。
 * 1 行だけ残して消す。
 */
export const CLEANUP_SCRIPT = `try { localStorage.removeItem('befold-lang'); } catch (e) {}`

export type Feature = { ja: [string, string]; en: [string, string] }

export const FEATURES: Feature[] = [
  {
    ja: [
      'Quick Open (⌘P)',
      'ファイル名のあいまい検索で目的のファイルへ一息で。空欄なら最近開いたファイルが並び、入力するとブックマークも検索対象になる。./ や ../ のパス入力にも対応',
    ],
    en: [
      'Quick Open (⌘P)',
      'Fuzzy-search filenames to jump straight to a file. An empty query lists recent files, and typing also searches your bookmarks. ./ or ../ path input works too',
    ],
  },
  {
    ja: [
      'サイドバー & スワイプ',
      '⌘S でサイドバーを開き、フォルダを辿って名前で絞り込む。⌘[ / ⌘] とトラックパッドの2本指スワイプで読んだファイルを行き来できる',
    ],
    en: [
      'Sidebar & Swipe',
      'Open the sidebar with ⌘S to walk folders and filter by name. Move between files you have read with ⌘[ / ⌘] or a two-finger trackpad swipe',
    ],
  },
  {
    ja: [
      'CLI から開く',
      'befold path/... で複数ファイルをまとめて開く。--sidebar / --source / --diff / --line / --line-numbers / --new-window などの表示指定、表示可否だけを確かめる --check、--bookmark も使える',
    ],
    en: [
      'Open from the CLI',
      'befold path/... opens several files at once. Display flags like --sidebar, --source, --diff, --line, --line-numbers and --new-window, plus --check to verify a file opens and --bookmark',
    ],
  },
  {
    ja: [
      'ライブリロード',
      '外部のエディタや AI がファイルを書き換えると即座にプレビューへ反映。保存時に作り直されるファイルやリネーム・移動にも追従する',
    ],
    en: [
      'Live Reload',
      'Every change from an external editor or an AI lands in the preview instantly — including files recreated on save, renames and moves',
    ],
  },
  {
    ja: [
      'Git 差分表示',
      'ブランチで加えた変更を、コミット済みの分までまとめてソースの差分で読める。Markdown と CSV/TSV はレンダリングしたまま変更箇所を色分けして見ることもできる。レンダリング / ソースの切替は ⌘1 / ⌘2、差分のオン・オフは ⌘3（どちらの表示のままでも差分を重ねられる）、差分の上下・左右レイアウトは ⌘\\ で。差分を出したままファイルを切り替えて、次々にレビューできる',
    ],
    en: [
      'Git Diff View',
      'Read what your branch changes — committed work included — as a source diff, or see Markdown and CSV/TSV changes highlighted right in the rendered view. Switch rendered / source with ⌘1 / ⌘2 and turn the diff on or off with ⌘3 — it stays on as you switch, flip the diff layout between stacked and side by side with ⌘\\. Move from file to file with the diff still showing to review one after another',
    ],
  },
  {
    ja: [
      '変更ファイルがわかるサイドバー',
      '変更のあったファイルに 1 文字と色のバッジが付き、フォルダーには配下の変更が集約される。ステージ済み・未ステージ・未追跡・ブランチでコミット済みを見分けられ、⌃⌘G で変更ファイルだけに絞り込める',
    ],
    en: [
      'A Sidebar That Knows Your Changes',
      'Changed files carry a one-letter colored badge, and folders roll up the changes beneath them. Staged, unstaged, untracked and committed-on-branch are told apart, and ⌃⌘G narrows the list to changed files only',
    ],
  },
  {
    ja: [
      '大きなファイルも開ける',
      'Markdown・CSV/TSV・ソースコードは分割して読み込むので、最大 100MB のファイルも待たされずに開ける。続きは「続きを読み込む」で',
    ],
    en: [
      'Large Files, Too',
      'Markdown, CSV/TSV and source code load in chunks, so files up to 100MB open without a wait. Pull in the rest with “Load More”',
    ],
  },
  {
    ja: [
      'QuickLook 対応',
      'QuickLook 拡張を同梱。Finder でファイルを選んでスペースキーを押すだけで、アプリを開かずに Mermaid や Markdown をレンダリング表示できる',
    ],
    en: [
      'QuickLook Support',
      'Ships a QuickLook extension. Select a file in Finder and hit space to see Mermaid or Markdown rendered — no need to open the app',
    ],
  },
]

/** Features グリッドの下に列挙する、際立たせるほどではない機能。 */
export const MORE_FEATURES: Feature[] = [
  {
    ja: [
      '安全に読める（ローカル完結）',
      '文書の中身が外へ出ることはない。通信はアップデートの確認とダウンロードのときだけで、サーバーはその記録を利用状況の集計に使うが、ファイルの情報は含まない。開いた文書に埋め込まれたリモート画像やスクリプトもネットワーク層で遮断する',
    ],
    en: [
      'Safe to Open (Local Only)',
      'Nothing about the document leaves your Mac. befold goes online only to check for and download updates, and the server logs those requests for usage counts without any information about your files. Remote images or scripts embedded in a file are blocked at the network layer',
    ],
  },
  {
    ja: [
      'git を知っているリンク解決',
      'Markdown 内のパスは実在するものだけリンクになる。相対パスで見つからなければ git の追跡ファイルから探し当て、worktree やブランチを切り替えても追従する',
    ],
    en: [
      'Git-Aware Link Resolution',
      'Only paths that really exist become links. When a relative path misses, befold finds the file among git-tracked ones — and keeps up when you switch worktrees or branches',
    ],
  },
  {
    ja: [
      '最近使ったリポジトリ',
      'ファイルメニューから最近開いたリポジトリを、当時のタブ構成ごと開き直せる。worktree は本体リポジトリの下にまとまって並ぶ',
    ],
    en: [
      'Recent Repositories',
      'Reopen a recently used repository from the File menu, tabs and all. Worktrees are grouped under their main repository',
    ],
  },
  {
    ja: [
      '多彩なフォーマット対応',
      `.mmd, .md, .svg, .html, .csv, .tsv のレンダリング表示に加え、.png, .jpg, .gif, .webp, .pdf, ソースコード（${CODE_EXTENSIONS.length} 種類の拡張子）にも対応。文字コードは UTF-8/16/32・Shift_JIS・EUC-JP を自動判別`,
    ],
    en: [
      'Wide Format Support',
      `Renders .mmd, .md, .svg, .html, .csv, .tsv — plus displays .png, .jpg, .gif, .webp, .pdf, and source code (${CODE_EXTENSIONS.length} file extensions). Detects UTF-8/16/32, Shift_JIS and EUC-JP automatically`,
    ],
  },
  {
    ja: [
      '比較基準の切り替え',
      'git の差分とバッジの比較基準を「このブランチの変更」「作業中の変更」から選べる（親ブランチが別にあるときは「スタック全体の変更」も）。サイドバーヘッダーのメニューか表示メニューから切り替え、窓ごとに効く',
    ],
    en: [
      'Switchable Comparison Target',
      'Choose what git diffs and badges compare against: “Changes in this branch” or “Working changes” (plus “Changes in the whole stack” when the branch has a separate parent). Switch from the sidebar header menu or the View menu, per window',
    ],
  },
  {
    ja: [
      'スライド窓',
      'サイドバーでファイルを右クリックして「スライドモードで開く」と、サイドバーもツールバーも無い 16:9 の窓で映せる。1 ファイルを 1 枚として、Space や ↓ で次、Shift+Space・Backspace・↑ で前のファイルへ送る。LT に befold 自身を使える',
    ],
    en: [
      'Slide Windows',
      'Right-click a file in the sidebar and choose “Open in Slide Mode” to show it in a 16:9 window with no sidebar or toolbar. Each file is a slide: Space or ↓ moves to the next file, Shift+Space, Backspace or ↑ to the previous one — handy for giving a talk with befold itself',
    ],
  },
  {
    ja: [
      'PDF 内検索',
      'PDF も ⌘F で文書内を検索できる。一致した語がすべて強調され、件数の表示と前後への移動、大文字小文字の区別の切り替えに対応する',
    ],
    en: [
      'Search Inside PDFs',
      'Press ⌘F in a PDF to search the document. Every match is highlighted, with a match count, previous/next navigation and a case-sensitivity toggle',
    ],
  },
  {
    ja: [
      'レンダリング / ソース切替',
      '⌘U でレンダリング表示とソース表示をワンタッチ切替。ソースはシンタックスハイライトと ⌘L の行番号付き。⌘F の検索は正規表現・大文字小文字・単語単位に対応',
    ],
    en: [
      'Rendered / Source Toggle',
      'Switch between rendered and source view with ⌘U. Source view has syntax highlighting and line numbers via ⌘L. Find (⌘F) supports regex, case and whole-word matching',
    ],
  },
  {
    ja: [
      'タブ & セッション復元',
      'macOS ネイティブのタブ対応。前回のタブ構成は次回起動時に自動復元され、ズーム率・表示モード・スクロール位置はファイルごとに記憶する',
    ],
    en: [
      'Tabs & Session Restore',
      'Native macOS tabs. Your previous tab layout is restored on next launch, and zoom, view mode and scroll position are remembered per file',
    ],
  },
  {
    ja: [
      'ズーム & ダークモード',
      '⌘+/⌘-/⌘0 でズーム操作。macOS のダークモードに自動追従し、ソース表示のフォントは設定から変更できる',
    ],
    en: [
      'Zoom & Dark Mode',
      'Zoom with ⌘+/⌘-/⌘0. Follows macOS dark mode automatically, and the source-view font is configurable in Settings',
    ],
  },
  {
    ja: ['アプリ内アップデート', '新しいバージョンが利用可能になると通知。ワンクリックで更新'],
    en: ['In-App Updates', 'Notifies when a new version is available. One-click update'],
  },
]

/**
 * GitHub リボン + タイトル + ページナビ + 言語切替。全ページ共通。
 *
 * 言語切替は `<a>` で、宛先は同じ論理ページの各バリアント（`variantsOf`）。
 * 以前は `<button onclick>` で DOM の `hidden` を付け替えていたが、その形だと
 * 表示言語が URL に現れず、hreflang も出せなかった。現在地は `aria-current` で
 * 示す——テキスト内容の比較で active を決めていた旧実装（絵文字との一致を見て
 * いた）は、表記を変えると黙って壊れる形だった。
 */
export const SiteHeader: FC<{ title: string; entry: SitePage }> = ({ title, entry }) => (
  <>
    <a
      class="github-ribbon"
      href={REPO_URL}
      target="_blank"
      rel="noopener"
      aria-label={t(entry.lang, { ja: 'GitHub でソースを見る', en: 'View source on GitHub' })}
    >
      <span>GitHub</span>
    </a>

    <header>
      <h1>{title}</h1>
      <SiteNav entry={entry} />
      <nav class="lang-switcher" aria-label={t(entry.lang, { ja: '言語', en: 'Language' })}>
        {variantsOf(entry.page).map((variant) => (
          <a
            class="lang-btn"
            href={variant.path}
            hreflang={variant.lang}
            lang={variant.lang}
            {...(variant.lang === entry.lang ? { 'aria-current': 'page' } : {})}
          >
            {LANG_LABEL[variant.lang]}
          </a>
        ))}
      </nav>
    </header>
  </>
)

/**
 * ヘッダーのページナビ。項目は `navPagesFor` が返す固定ページで、パスは
 * `SITE_PAGES` から引く（`pathFor` と同じ表）。ここにパスを書き写さない。
 *
 * ラベルは `Record<FixedPage, Localized>` なので、固定ページを足したときに
 * ラベルの付け忘れが型で落ちる。
 *
 * 現在地は言語切替と同じく `aria-current="page"` で示す。記事ページはナビに
 * 項目を持たないため、どれも current にならない——記事から一覧へ戻る動線は
 * パンくず（`article.tsx`）が持っている。
 */
const SiteNav: FC<{ entry: SitePage }> = ({ entry }) => (
  <nav class="site-nav" aria-label={t(entry.lang, { ja: 'サイト内', en: 'Site' })}>
    {navPagesFor(entry.lang).map((item) => (
      <a
        class="site-nav-link"
        href={item.path}
        {...(item.page === entry.page ? { 'aria-current': 'page' } : {})}
      >
        {t(entry.lang, NAV_LABEL[item.page])}
      </a>
    ))}
  </nav>
)

/** ナビ項目の表記。固定ページを足したらここもコンパイルエラーになる。 */
const NAV_LABEL: Record<FixedPage, Localized> = {
  '/': { ja: 'ホーム', en: 'Home' },
  '/features': { ja: '機能', en: 'Features' },
  '/releases': { ja: 'リリース', en: 'Releases' },
  '/usecases': { ja: '事例', en: 'Use cases' },
}

/** 言語切替ボタンの表記。日本語は国旗、英語は EN。 */
const LANG_LABEL: Record<PageLang, string> = { ja: '\u{1F1EF}\u{1F1F5}', en: 'EN' }

export const SiteFooter: FC = () => (
  <footer>
    <p>
      <a href={REPO_URL}>GitHub</a> · MIT License · © 2026{' '}
      <a href="https://www.degino.com">Degino Inc.</a>
    </p>
  </footer>
)
