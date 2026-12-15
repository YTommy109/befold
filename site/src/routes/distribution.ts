import { Hono } from 'hono'
import type { Context } from 'hono'

import { recordEvent } from '../events'
import type { AppEnv } from '../index'
import {
  APPCAST_KEY,
  archiveDMGKey,
  isDMGFileName,
  isStableTag,
  LATEST_KEY,
  latestPointerSchema,
  resolveDMGKey,
} from '../lib/dist'
import {
  APPCAST_UPSTREAM,
  latestDMG,
  releaseAssetURL,
  RELEASES_LATEST_URL,
  type Channel,
} from '../lib/github'
import { notFoundResponse } from '../views/not-found'

/**
 * 配布の経路。LP のダウンロードボタン（/download）・Sparkle の自動更新（/dl と
 * appcast）・旧バージョン一覧（/releases/:tag/:file）から、DMG と appcast を返す。
 *
 * どの経路も R2 を正とし、無ければ GitHub へ落とす。人間向けのページ
 * （`public.tsx`）とは、計測の記録が download / update_check / github_fallback で
 * あって visit ではない点で分かれる。
 */
export const distributionRoutes = new Hono<AppEnv>()

/**
 * 配布 LP のダウンロードボタンの宛先。stable の最新 DMG を R2 から返す。
 *
 * `/dl` へリダイレクトはしない。経路ごとに 1 回だけ記録する形にしておかないと、
 * LP からの新規獲得と Sparkle の自動更新が二重計上・混在するため。
 */
distributionRoutes.get('/download', async (c) => {
  const pointer = await readLatestPointer(c)

  if (pointer === null) {
    // R2 に最新ポインタが無い（移行前・put 失敗・stable 未リリース）。
    // 導線は途切れさせず、従来どおり GitHub 側の解決へ落とす。
    const dmg = await latestDMG()
    recordEvent(c, { kind: 'github_fallback', fallback: 'release-api' })
    recordEvent(c, {
      kind: 'download',
      version: dmg?.version ?? null,
      channel: 'stable',
      source: 'lp',
    })
    return c.redirect(dmg?.url ?? RELEASES_LATEST_URL, 302)
  }

  recordEvent(c, { kind: 'download', version: pointer.version, channel: 'stable', source: 'lp' })
  return serveDMG(c, pointer.version, pointer.file)
})

/**
 * appcast の enclosure が指す配信ルート。Sparkle の自動更新がここを通る。
 *
 * タグとファイル名は `resolveDMGKey` で検証してから R2 キーにする。
 * リクエストのパスをそのままキーへ連結すると、バケット内の配信対象でない
 * オブジェクト（latest.json など）まで読み出せてしまう。
 */
distributionRoutes.get('/dl/:tag/:file', (c) => {
  const tag = c.req.param('tag')
  const file = c.req.param('file')
  const channel = tag.includes('-') ? 'develop' : 'stable'

  recordEvent(c, { kind: 'download', version: tag, channel, source: 'sparkle' })
  return serveDMG(c, tag, file)
})

/**
 * 旧バージョン一覧（/releases）からの配信。
 *
 * `/dl` を流用しない。理由は 2 つあり、どちらも記録の意味に関わる。
 * (1) `/dl` は Sparkle 専用で `source: 'sparkle'` 固定であり、人間が旧版へ
 * 戻した行為を自動アップデートとして数えてしまう。(2) `/dl` の
 * `resolveDMGKey` はファイル名を現在の規約（`befold-<tag>.dmg`）に固定して
 * いるが、v1.3.3 以前の実アセット名は `mmdview-<tag>.dmg` で、正常な配信が
 * まるごと `dmg-invalid`（＝配布対象でないリクエスト）として記録される。
 *
 * 配るのは stable だけ。タグの形の検証だけでは `-dev.N` を通してしまい、
 * 一覧に出していない開発版が URL 直打ちで配れる。
 */
distributionRoutes.get('/releases/:tag/:file', async (c) => {
  const tag = c.req.param('tag')
  const file = c.req.param('file')

  if (!isStableTag(tag) || !isDMGFileName(file)) return notFoundResponse(c)

  const key = archiveDMGKey(tag, file)
  const object = await c.env.DIST.get(key)

  recordEvent(c, { kind: 'download', version: tag, channel: 'stable', source: 'archive' })

  if (object === null) {
    // 旧版が R2 に無いのは配置漏れではない（R2 へ置き始める前のタグは GitHub に
    // しか実体が無い）。`dmg` と混ぜると「配布の穴」の系列が旧版のダウンロードで
    // 埋まるため、必ず別の値で記録する。
    recordEvent(c, { kind: 'github_fallback', fallback: 'archive-dmg', version: tag })
    return c.redirect(releaseAssetURL(tag, file), 302)
  }

  return dmgResponse(object, file)
})

/**
 * R2 の DMG を返す。無ければ GitHub Releases の同名アセットへ 302 する。
 *
 * 302 する理由は 2 つあり、**記録では必ず分ける**。`resolveDMGKey` が弾いた
 * （`dmg-invalid`）のは配布対象でないリクエストで、R2 の欠落（`dmg`）ではない。
 * 同じ 302 という応答の形で丸めると、パス探索の類いが「配布の穴」として数えられ、
 * GitHub 経路を止めてよいかの判断（ADR 0007 / TASK-489）が読めなくなる。
 * 応答自体はどちらも従来どおり GitHub へ送る（導線を途切れさせない）。
 */
async function serveDMG(c: Context<AppEnv>, tag: string, file: string): Promise<Response> {
  const key = resolveDMGKey(tag, file)
  const object = key === null ? null : await c.env.DIST.get(key)

  if (object === null) {
    const fallback = key === null ? 'dmg-invalid' : 'dmg'
    recordEvent(c, { kind: 'github_fallback', fallback, version: tag })
    return c.redirect(releaseAssetURL(tag, file), 302)
  }

  return dmgResponse(object, file)
}

/**
 * R2 から読んだ DMG の応答。Sparkle 経路と旧バージョン経路で共有する。
 *
 * 応答の形（ヘッダの組）を経路ごとに書くと、片方だけ Content-Disposition を
 * 落とすような差が黙って入る。記録の意味は経路ごとに違うが、応答は同じ。
 */
function dmgResponse(object: R2ObjectBody, file: string): Response {
  return new Response(object.body, {
    status: 200,
    headers: {
      'Content-Type': 'application/x-apple-diskimage',
      'Content-Length': String(object.size),
      'Content-Disposition': `attachment; filename="${file}"`,
      // 成果物はタグごとに不変なので長期キャッシュしてよい。
      'Cache-Control': 'public, max-age=31536000, immutable',
      ETag: object.httpEtag,
    },
  })
}

/** stable の最新バージョンを指す R2 上のポインタを読む。壊れていれば null。 */
async function readLatestPointer(c: Context<AppEnv>) {
  const object = await c.env.DIST.get(LATEST_KEY)
  if (object === null) return null

  const parsed = latestPointerSchema.safeParse(await object.json().catch(() => null))
  return parsed.success ? parsed.data : null
}

distributionRoutes.get('/appcast.xml', (c) => proxyAppcast(c, 'stable'))
distributionRoutes.get('/appcast-develop.xml', (c) => proxyAppcast(c, 'develop'))

/**
 * appcast を返しつつ update_check を記録する。
 *
 * R2 を正とし、そこに無いときだけ GitHub をプロキシする。フォールバックは
 * 移行期の経路であって恒常的な二重の真実ではない（リリースワークフローは
 * R2 への put が失敗したらジョブごと失敗する）。
 *
 * `github_fallback`（R2 に appcast が無く GitHub をプロキシした）の記録は
 * `loadAppcast` の中で行う。キャッシュに当たった周期はそこを通らないため、
 * この経路のフォールバック数は最大 300 秒ぶん過小に出る。update_check 自体は
 * キャッシュ判定より前に記録するのでこの影響を受けない。
 *
 * 応答は caches.default に 300 秒入れる。Cache-Control だけではクライアント／
 * 中間キャッシュにしか効かず、アップデートチェックのたびに R2 のクラス B
 * 操作が発生するため。記録はキャッシュ判定より前に必ず行う（先にキャッシュを
 * 返すとアップデート確認数が過小になる）。
 */
async function proxyAppcast(c: Context<AppEnv>, channel: Channel): Promise<Response> {
  recordEvent(c, { kind: 'update_check', channel })

  const cacheKey = new Request(new URL(c.req.url).toString(), { method: 'GET' })
  const cached = await caches.default.match(cacheKey)
  if (cached !== undefined) return cached

  const response = await loadAppcast(c, channel)
  if (response.status === 200) {
    c.executionCtx.waitUntil(caches.default.put(cacheKey, response.clone()))
  }
  return response
}

/** appcast の本体を R2（無ければ GitHub）から読む。キャッシュ判定は呼び出し側。 */
async function loadAppcast(c: Context<AppEnv>, channel: Channel): Promise<Response> {
  const object = await c.env.DIST.get(APPCAST_KEY[channel])
  if (object !== null) {
    return new Response(object.body, {
      status: 200,
      headers: {
        'Content-Type': 'application/xml; charset=utf-8',
        'Cache-Control': 'public, max-age=300',
        ETag: object.httpEtag,
      },
    })
  }

  recordEvent(c, { kind: 'github_fallback', fallback: 'appcast', channel })
  const upstream = await fetch(APPCAST_UPSTREAM[channel], {
    headers: { 'User-Agent': 'befold-site' },
    cf: { cacheTtl: 300, cacheEverything: true },
  }).catch(() => null)

  if (upstream === null || !upstream.ok) {
    return c.text('appcast upstream unavailable', 502)
  }

  return new Response(upstream.body, {
    status: 200,
    headers: {
      'Content-Type': 'application/xml; charset=utf-8',
      'Cache-Control': 'public, max-age=300',
    },
  })
}
