/**
 * この Worker が応答するホスト名の定義。ホスト名リテラルはここだけに置く。
 *
 * 散らすと、次にホストが増えたときに片側だけ直る（ADR 0007 の決定 6）。
 * workers.dev の旧ホストは 2026-12-04 に停止した（ADR 0011 の決定 4、
 * `wrangler.toml` の `workers_dev = false`）。旧ホストの定数は、停止前に記録した
 * 行（`events.host`）をダッシュボードで読むためと、旧ホストの `/dashboard` を
 * 確定的に 404 にする防御（`routes/dashboard.tsx`）のために残す。
 */

/** 本番の独自ドメイン。 */
export const CANONICAL_HOST = 'befold.degino.com'

/** 本番の workers.dev ホスト。2026-12-04 に停止済み（ADR 0011 の決定 4）。 */
export const LEGACY_HOST = 'befold.tommy109.workers.dev'

/** staging の独自ドメイン。 */
export const STAGING_HOST = 'staging.befold.degino.com'

/** staging の workers.dev ホスト。本番と同時に停止済み。 */
export const LEGACY_STAGING_HOST = 'befold-staging.tommy109.workers.dev'

/**
 * 自己ホストの集合。ここに含まれるホストからの遷移は参照元として記録しない。
 *
 * 本番・staging の新旧 4 ホストを入れる。移行期は旧ホストの LP から新ドメインへ
 * 遷移するが、これは外部からの流入ではないので参照元の集計
 * （`src/analytics/breakdowns.ts` の `breakdown(db,'referrer')`）に混ぜてはならない。
 */
export const SELF_HOSTS: ReadonlySet<string> = new Set([
  CANONICAL_HOST,
  LEGACY_HOST,
  STAGING_HOST,
  LEGACY_STAGING_HOST,
])

/**
 * このリクエストにとっての自己ホスト集合を作る。
 *
 * 既知の 4 ホストに、いま来ているホストを足す。リクエストホストを足すのは
 * `wrangler dev`（localhost:8787）や preview URL のように既知でないホストで
 * 配信されている場合に、自サイト内の遷移を参照元として記録しないため。
 * 逆にリクエストホストだけでは「いま来ているホスト以外の自ホスト」を除外できず、
 * 新旧ホスト間の遷移が外部参照元になる。両方が要る。
 */
export function selfHostsFor(requestHost: string): ReadonlySet<string> {
  return new Set([...SELF_HOSTS, requestHost])
}

/**
 * 計測に記録するホストのラベル。既知ホストは名前そのもの、それ以外は 'other'。
 *
 * 生の Host ヘッダを記録しない。任意の値を送れるヘッダをそのまま列へ入れると
 * カーディナリティが発散し、ホスト別の内訳が読めなくなる。既知でないホスト
 * （preview URL・`wrangler dev` の localhost・偽装 Host）は 1 つに丸める。
 */
export const OTHER_HOST = 'other'

/** 記録しうるホストの列挙。ダッシュボードは 0 件のホストもこの順で必ず並べる。 */
export const RECORDED_HOSTS = [
  CANONICAL_HOST,
  LEGACY_HOST,
  STAGING_HOST,
  LEGACY_STAGING_HOST,
  OTHER_HOST,
] as const

export type RecordedHost = (typeof RECORDED_HOSTS)[number]

/**
 * リクエストのホストを記録用のラベルへ分類する。
 *
 * ホスト名リテラルはこのファイルだけに置く（ADR 0007 の決定 6）。分類を
 * `src/events.ts` 側で書くと、次にホストが増えたときに片側だけ直る。
 */
export function classifyHost(requestHost: string): RecordedHost {
  const known = RECORDED_HOSTS.find((host) => host === requestHost)
  return known ?? OTHER_HOST
}
