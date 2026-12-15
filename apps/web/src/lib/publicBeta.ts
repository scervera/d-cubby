/**
 * D-cubby is a public beta. First-run setup requires the owner to acknowledge it (stored on
 * the organization by the API). Workspaces set up before that see a notice instead, never
 * a lock: they keep full access to their files.
 */

/** What the signed-in app shell shows about the beta, besides the header label. */
export type BetaBannerState =
  /** Acknowledged for this organization (or not known yet): the header label only. */
  | 'none'
  /** Not acknowledged, and this user may acknowledge it for the organization. */
  | 'acknowledge'
  /** Not acknowledged; an owner or admin can acknowledge it. */
  | 'notice'

export function betaBannerState(
  config: { beta_acknowledged?: boolean } | null | undefined,
  user: { permissions: { admin: boolean } } | null | undefined,
): BetaBannerState {
  // Signed out, or the config hasn't loaded: don't flash a banner.
  if (!config || !user || config.beta_acknowledged !== false) return 'none'
  return user.permissions.admin ? 'acknowledge' : 'notice'
}

/** The body of POST /api/v1/setup. beta_acknowledged is required by the API. */
export function setupPayload(input: {
  setupToken: string
  betaAcknowledged: boolean
  orgName: string
  locale: string
  retentionDays: number
  ownerName: string
  email: string
  password: string
}) {
  return {
    setup_token: input.setupToken.trim(),
    beta_acknowledged: input.betaAcknowledged,
    organization: { name: input.orgName.trim(), default_locale: input.locale, retention_days: input.retentionDays },
    user: { name: input.ownerName.trim(), email: input.email.trim(), password: input.password },
  }
}
