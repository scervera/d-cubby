import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'

import { locales } from '@/i18n/config'
import { betaBannerState, setupPayload } from './publicBeta'

const admin = { permissions: { admin: true } }
const editor = { permissions: { admin: false } }

describe('betaBannerState', () => {
  it('shows nothing extra once the workspace acknowledged the beta', () => {
    expect(betaBannerState({ beta_acknowledged: true }, admin)).toBe('none')
    expect(betaBannerState({ beta_acknowledged: true }, editor)).toBe('none')
  })

  it('asks owners and admins of an existing, unacknowledged workspace to acknowledge it', () => {
    expect(betaBannerState({ beta_acknowledged: false }, admin)).toBe('acknowledge')
  })

  it('shows other users the notice without anything to block on', () => {
    expect(betaBannerState({ beta_acknowledged: false }, editor)).toBe('notice')
  })

  it("doesn't flash a banner before the config or user is known", () => {
    expect(betaBannerState(null, admin)).toBe('none')
    expect(betaBannerState({}, admin)).toBe('none')
    expect(betaBannerState({ beta_acknowledged: false }, null)).toBe('none')
  })
})

describe('setupPayload', () => {
  it('sends the acknowledgment with the new workspace', () => {
    const body = setupPayload({
      setupToken: ' tok ', betaAcknowledged: true, orgName: ' Acme ', locale: 'fr', retentionDays: 14,
      ownerName: ' Olive ', email: ' olive@example.com ', password: 'correct-horse-battery',
    })
    expect(body).toEqual({
      setup_token: 'tok',
      beta_acknowledged: true,
      organization: { name: 'Acme', default_locale: 'fr', retention_days: 14 },
      user: { name: 'Olive', email: 'olive@example.com', password: 'correct-horse-battery' },
    })
  })
})

describe('beta messages', () => {
  const read = (locale: string) =>
    JSON.parse(readFileSync(join(__dirname, '../../messages', locale, 'common.json'), 'utf8')).beta as Record<string, string>

  it('uses the agreed English wording', () => {
    const en = read('en')
    expect(en.title).toBe('Public Beta · Not for production use')
    expect(en.message).toBe(
      'D-cubby is available for testing and feedback. Do not use it for mission-critical data or as the only copy of any file. ' +
        'Use sample files or copies of existing assets, keep the originals outside D-cubby, and verify that you can restore from a backup before upgrading.',
    )
    expect(en.acknowledge).toBe('I understand this is a beta and will keep independent copies of my files.')
  })

  it('is translated in every language', () => {
    const keys = Object.keys(read('en')).sort()
    for (const locale of locales) expect(Object.keys(read(locale)).sort(), locale).toEqual(keys)
  })
})
