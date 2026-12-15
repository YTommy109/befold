import type { FC } from 'hono/jsx'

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
