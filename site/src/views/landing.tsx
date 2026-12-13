import type { FC } from 'hono/jsx'

import { pathFor, type PageLang, type SitePage } from '../lib/pages'
import { T, t, type Localized } from './i18n'
import { SCREENSHOTS } from './landing-screenshots'
import { DOWNLOAD_PATH, downloadHref, REPO_URL, REQUIRED_OS } from './shared'
import { PageShell } from './shell'

/** og:title / og:description を <title> / description と二重管理しないための定数。 */
const PAGE_TITLE: Localized = {
  ja: 'befold — macOS 向けファイルビューア',
  en: 'befold — File Viewer for macOS',
}

const PAGE_DESCRIPTION: Localized = {
  ja: 'befold は Markdown をあるがままの場所で読むための軽量な macOS ビューアです。Claude Code や Codex のようなコーディングエージェントが生成したドキュメントをレビューしたり、Finder でスペースキーを押すだけで GitHub と同じ見た目・Mermaid の作図・自動リロード付きで Markdown を読めます。',
  en: 'befold is a lightweight macOS viewer for reading Markdown where it already lives. Review the documents that coding agents like Claude Code and Codex generate, or just press Space in Finder to read a Markdown file with GitHub-style rendering, Mermaid diagrams and live reload.',
}

const OG_IMAGE_ALT: Localized = {
  ja: 'befold — Mermaid の図を含む Markdown ドキュメントを表示している macOS のファイルビューア',
  en: 'befold — a macOS file viewer showing a Markdown document with an embedded Mermaid diagram',
}

/**
 * 検索エンジン・AI 検索が読む構造化データ。
 * 対応 OS は本文の「動作要件」と同じ macOS 14.2 以降で揃える。
 *
 * `description` はページの言語に合わせる。構造化データの文面はページ上に見えて
 * いる内容と一致している必要があり、言語ごとに URL が分かれた以上、英語固定に
 * すると日本語ページで一致しなくなる。`operatingSystem` だけは技術的な値なので
 * 英語表記のまま揃える。
 */
function structuredData(origin: string, entry: SitePage): string {
  return JSON.stringify({
    '@context': 'https://schema.org',
    '@type': 'SoftwareApplication',
    name: 'befold',
    description: t(entry.lang, PAGE_DESCRIPTION),
    url: `${origin}${entry.path}`,
    applicationCategory: 'DeveloperApplication',
    operatingSystem: REQUIRED_OS.en,
    downloadUrl: `${origin}${DOWNLOAD_PATH}`,
    softwareHelp: REPO_URL,
    image: `${origin}/images/ogp.png`,
    license: 'https://opensource.org/licenses/MIT',
    author: { '@type': 'Organization', name: 'Degino Inc.', url: 'https://www.degino.com' },
    offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
  })
}

const Hero: FC<{ lang: PageLang }> = ({ lang }) => (
  <section class="hero">
    {lang === 'ja' ? (
      <>
        <h2>変更されたファイルだけを、レンダリング状態で読む。</h2>
        <p>
          Markdown や CSV の差分を描画したまま確かめられる<strong>Mac 専用</strong>の軽量ビューア。
          <br />
          GitHub のように、ツリーを変更ファイルだけに絞り込むこともできる。
        </p>
      </>
    ) : (
      <>
        <h2>Read only the changed files, fully rendered.</h2>
        <p>
          A lightweight <strong>Mac-only</strong> viewer that shows Markdown and CSV diffs fully
          rendered.
          <br />
          Like on GitHub, you can also narrow the file tree to just the changed files.
        </p>
      </>
    )}
    <a href={downloadHref('/')} class="btn-primary">
      <T lang={lang} ja="Mac 版をダウンロード" en="Download for Mac" />
    </a>
    {/* ダウンロード前に対象 OS が伝わるよう、ボタン直下にも動作要件を置く。 */}
    <p class="hero-note">
      {lang === 'ja' ? (
        <>{REQUIRED_OS.ja}が必要です。Windows / Linux 版はありません。</>
      ) : (
        <>Requires {REQUIRED_OS.en}. There is no Windows or Linux version.</>
      )}
    </p>
    <video
      class="demo-video"
      src="/images/review-demo.mp4"
      poster="/images/review-demo-poster.png"
      width="960"
      height="600"
      autoplay
      loop
      muted
      playsinline
      preload="metadata"
      aria-label={t(lang, {
        ja: 'サイドバーのツリーを変更ファイルだけに絞り込むと変更のあるフォルダーが開き、Markdown を選ぶと描画したままの差分が赤と緑で表示される様子',
        en: 'Narrowing the sidebar tree to changed files opens the folders with changes, and selecting a Markdown file shows its diff fully rendered in red and green',
      })}
    />
  </section>
)

/**
 * QuickLook の訴求。説明はトップでは見出しの一文と動画に絞り、詳しくは記事へ回す。
 * 動画は autoplay するが、reduced-motion のときは /demo-video.js が止めて操作可能にする。
 */
const QuickLook: FC<{ lang: PageLang }> = ({ lang }) => (
  <section class="philosophy quicklook">
    <p class="philosophy-lead">
      <T
        lang={lang}
        ja="QuickLook 対応。Finder でスペースキーを押すだけで、図まで読める。"
        en="QuickLook support: press Space in Finder and read it, diagrams included."
      />
    </p>
    <video
      class="demo-video"
      src="/images/quicklook-demo.mp4"
      poster="/images/quicklook-demo-poster.png"
      width="960"
      height="698"
      autoplay
      loop
      muted
      playsinline
      preload="metadata"
      aria-label={t(lang, {
        ja: 'Finder で Markdown を選んでスペースキーを押すと、QuickLook に Mermaid の図入りで描画される様子',
        en: 'Selecting a Markdown file in Finder and pressing Space shows it in QuickLook with its Mermaid diagram rendered',
      })}
    />
    <p class="listing-note">
      <a href={pathFor('/usecases/finder-markdown-preview', lang)}>
        <T
          lang={lang}
          ja="なぜ Finder では素のテキストになるのか"
          en="Why Finder shows Markdown as plain text"
        />
      </a>
    </p>
  </section>
)

const Screenshots: FC<{ lang: PageLang }> = ({ lang }) => (
  <section class="screenshot">
    <h3>
      <T lang={lang} ja="多彩なビューア" en="One viewer, many formats" />
    </h3>
    <div class="carousel">
      <div class="carousel-track">
        {SCREENSHOTS.map((shot) => (
          <div class="carousel-slide">
            {/* loading="lazy" は付けない。スライドは overflow:hidden の中を
                    transform で動かすため、Chrome がビューポート付近と判定せず
                    2 枚目以降が永久に読み込まれない。 */}
            <img src={shot.src} alt={t(lang, shot.alt)} decoding="async" />
            <p class={shot.kind === 'feature' ? 'carousel-caption feature' : 'carousel-caption'}>
              {shot.caption}
            </p>
          </div>
        ))}
      </div>
      <button
        class="carousel-prev"
        type="button"
        aria-label={t(lang, { ja: '前のスクリーンショット', en: 'Previous screenshot' })}
      >
        ‹
      </button>
      <button
        class="carousel-next"
        type="button"
        aria-label={t(lang, { ja: '次のスクリーンショット', en: 'Next screenshot' })}
      >
        ›
      </button>
      <div class="carousel-dots" />
    </div>
  </section>
)

/**
 * トップで扱わない機能・安全性・インストール手順は詳細ページへ回す。
 * 過去バージョンへの動線はナビに出さない（`FIXED_PAGES` の `nav: false`）ので、ここが唯一の入口。
 */
const MoreLinks: FC<{ lang: PageLang }> = ({ lang }) => (
  <section class="more-links">
    <a href={pathFor('/features', lang)} class="btn-secondary">
      <T lang={lang} ja="すべての機能を見る" en="See all features" />
    </a>
    <p class="install-note">
      <a href={pathFor('/releases', lang)}>
        <T lang={lang} ja="※ 過去バージョンが必要な方はこちら" en="* Need an older version?" />
      </a>
    </p>
  </section>
)

/**
 * 配布 LP。ダウンロードは計測用の /download 経由にする。
 *
 * origin を受け取るのは、OGP のクローラが絶対 URL しか解決できない一方で、
 * ホスト名をハードコードすると staging が本番の URL を指してしまうため。
 * entry は配信中のバリアント（`SITE_PAGES` の 1 行）で、表示言語・canonical・
 * hreflang はすべてここから決まる。
 */
export const Landing: FC<{ origin: string; entry: SitePage }> = ({ origin, entry }) => {
  const lang = entry.lang

  return (
    <PageShell
      origin={origin}
      entry={entry}
      title={t(lang, PAGE_TITLE)}
      description={t(lang, PAGE_DESCRIPTION)}
      ogType="website"
      imageAlt={t(lang, OG_IMAGE_ALT)}
      jsonLd={structuredData(origin, entry)}
    >
      <main>
        <Hero lang={lang} />
        <QuickLook lang={lang} />
        <Screenshots lang={lang} />
        <MoreLinks lang={lang} />
      </main>

      <script src="/carousel.js" />
      <script src="/demo-video.js" />
    </PageShell>
  )
}
