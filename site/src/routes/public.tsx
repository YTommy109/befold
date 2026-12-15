import { Hono } from 'hono'
import type { HtmlEscapedString } from 'hono/utils/html'

import { recordEvent } from '../events'
import type { AppEnv } from '../index'
import {
  DRAFT_PAGE,
  articleLangs,
  articlePath,
  draftArticles,
  draftPath,
  publishedArticles,
  type Article,
} from '../lib/articles'
import { stableReleases } from '../lib/github'
import { FIXED_PAGES, SITE_PAGES, variantsOf, type FixedPage, type SitePage } from '../lib/pages'
import { ArticlePage } from '../views/article'
import { articleHtml, hasArticleBody } from '../views/article-bodies'
import { Features } from '../views/features'
import { Landing } from '../views/landing'
import { Releases, type ReleaseListing } from '../views/releases'
import { Usecases } from '../views/usecases'

export const publicRoutes = new Hono<AppEnv>()

/**
 * LP と詳細ページを、日本語・英語それぞれの URL で登録する。
 *
 * ルートを 4 本手書きしない。`SITE_PAGES` を唯一の対応表にしておかないと、
 * パスの追加・変更のたびにルート登録・計測・sitemap・hreflang・旧ホストからの
 * 301 の 5 箇所が別々に直る形になる（`lib/pages.ts` の doc を参照）。
 *
 * `Cache-Control: no-store` は 4 本すべてに付ける。キャッシュに載った応答は
 * Worker を通らず計上できないため、付け忘れたページだけ計測が環境依存で欠ける。
 * ヘッダを外すだけでは足りない——Cache-Control も Expires も無い 200 応答は
 * ブラウザのヒューリスティックキャッシュに載り得る。
 */
for (const entry of FIXED_PAGES) {
  publicRoutes.get(entry.path, async (c) => {
    // display_lang は配信するビューの言語そのもの。パスの形からは導出しない。
    recordEvent(c, { kind: 'visit', page: entry.page, displayLang: entry.lang })
    // c.header は後続の c.html に反映されるため、本文を作る前に設定する。
    c.header('Cache-Control', 'no-store')

    const origin = new URL(c.req.url).origin
    return c.html(await PAGE_VIEWS[entry.page](origin, entry))
  })
}

/**
 * 記事のルート。固定ページと分けているのは、**本文が記事ごとに違う**ため
 * （`PAGE_VIEWS` のような 1 ページ 1 ビューの対応表に収まらない）。
 *
 * 公開記事とドラフトで違うのは URL と、計測に使う page 値だけ。描画は同じ
 * `ArticlePage` を通す——枠を分けると「ドラフトのときだけ表示が崩れている」に
 * 気づけない。
 *
 * ドラフトの page 値は記事ごとに分けず `DRAFT_PAGE` の 1 つへ畳む。公開前の
 * アクセスは記事ごとの粒度に価値がなく、内訳のカーディナリティだけが増える。
 */
function registerArticle(article: Article, isDraft: boolean): void {
  if (!hasArticleBody(article)) return

  for (const lang of articleLangs(article)) {
    // 公開する言語の本文が揃っていることは `article-bodies.ts` が読み込み時に
    // 検査済みなので、ここで null になることはない（型のためだけの分岐）。
    const bodyHtml = articleHtml(article, lang)
    if (bodyHtml === null) continue

    const path = isDraft ? draftPath(article, lang) : articlePath(article, lang)
    const entry: SitePage = { path, lang, page: article.page }

    publicRoutes.get(path, (c) => {
      recordEvent(c, {
        kind: 'visit',
        page: isDraft ? DRAFT_PAGE : article.page,
        displayLang: lang,
      })
      c.header('Cache-Control', 'no-store')

      const origin = new URL(c.req.url).origin
      return c.html(
        <ArticlePage origin={origin} entry={entry} article={article} bodyHtml={bodyHtml} />,
      )
    })
  }
}

for (const article of publishedArticles()) registerArticle(article, false)
for (const article of draftArticles()) registerArticle(article, true)

/**
 * 論理ページ 1 つを描くもの。**`Record<Page, ...>` にするのが要点。**
 *
 * かつては `entry.page === '/' ? <Landing/> : <Features/>` の三項で、2 ページ
 * しか無いことを前提にしていた。3 ページ目を足すと「どちらでもないものが
 * Features として描かれる」形で静かに壊れるため、ページを足したら型が漏れを
 * 指す形に変えた。
 */
const PAGE_VIEWS: Record<
  FixedPage,
  (origin: string, entry: SitePage) => Promise<HtmlEscapedString>
> = {
  '/': (origin, entry) => Promise.resolve(<Landing origin={origin} entry={entry} />),
  '/features': (origin, entry) => Promise.resolve(<Features origin={origin} entry={entry} />),
  '/releases': async (origin, entry) => {
    // 取得できなければ null のまま渡す。ビュー側が「取得できなかった」と
    // 「まだ 1 件も無い」を別の文面で出し分ける。
    const releases: ReleaseListing = await stableReleases()
    return <Releases origin={origin} entry={entry} releases={releases} />
  },
  '/usecases': (origin, entry) => Promise.resolve(<Usecases origin={origin} entry={entry} />),
}

// クロールさせるのは公開 LP だけ。/dashboard は認証付きの管理画面、
// /healthz と appcast は人間向けのページではないので列挙しない。
publicRoutes.get('/robots.txt', (c) => {
  const { origin } = new URL(c.req.url)
  const lines = ['User-agent: *', 'Allow: /', 'Disallow: /dashboard', '']
  const body = `${lines.join('\n')}Sitemap: ${origin}/sitemap.xml\n`
  return c.text(body, 200, { 'Cache-Control': 'public, max-age=3600' })
})

/** sitemap の priority / changefreq。LP を最上位に置く。 */
const priorityOf = (page: string): string => (page === '/' ? '1.0' : '0.8')
const changefreqOf = (page: string): string => (page === '/' ? 'weekly' : 'monthly')

/**
 * sitemap。`SITE_PAGES` の全バリアントを列挙し、相互の対応を xhtml:link で示す。
 *
 * 各 URL に**自分自身を含む**全バリアントの alternate を書く。検索エンジンは
 * 「各版が自分自身を含む全版を相互に指す」ことを対応関係の成立条件にしており、
 * 自己参照を落とすと対応が成立しない（head の hreflang と同じ規則）。
 */
publicRoutes.get('/sitemap.xml', (c) => {
  const { origin } = new URL(c.req.url)
  const entries = SITE_PAGES.map((entry) => {
    const alternates = variantsOf(entry.page)
      .map(
        (variant) =>
          `<xhtml:link rel="alternate" hreflang="${variant.lang}" href="${origin}${variant.path}"/>`,
      )
      .join('')
    return (
      `  <url><loc>${origin}${entry.path}</loc>${alternates}` +
      `<changefreq>${changefreqOf(entry.page)}</changefreq>` +
      `<priority>${priorityOf(entry.page)}</priority></url>\n`
    )
  }).join('')
  const body =
    '<?xml version="1.0" encoding="UTF-8"?>\n' +
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"' +
    ' xmlns:xhtml="http://www.w3.org/1999/xhtml">\n' +
    entries +
    '</urlset>\n'
  return new Response(body, {
    status: 200,
    headers: {
      'Content-Type': 'application/xml; charset=utf-8',
      'Cache-Control': 'public, max-age=3600',
    },
  })
})
