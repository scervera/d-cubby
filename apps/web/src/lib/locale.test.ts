import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'

import { locales } from '@/i18n/config'
import { languageChoices, localeForUser } from './locale'

describe('localeForUser', () => {
  it("prefers the user's own language", () => {
    expect(localeForUser('fr', 'es')).toBe('fr')
  })

  it("falls back to the organization's default, then English", () => {
    expect(localeForUser(null, 'es')).toBe('es')
    expect(localeForUser(undefined, null)).toBe('en')
  })

  it('ignores languages the web app has no translations for', () => {
    expect(localeForUser('xx', 'de')).toBe('de')
    expect(localeForUser('xx', 'yy')).toBe('en')
  })
})

describe('languageChoices', () => {
  it('lists every language once and marks the current one', () => {
    const choices = languageChoices('ht')
    expect(choices.map((c) => c.locale)).toEqual([...locales])
    expect(choices.filter((c) => c.current).map((c) => c.locale)).toEqual(['ht'])
  })
})

describe('language picker messages', () => {
  const read = (locale: string) =>
    JSON.parse(readFileSync(join(__dirname, '../../messages', locale, 'common.json'), 'utf8')).language as Record<string, string>

  it('are translated into every language', () => {
    const keys = Object.keys(read('en')).sort()
    for (const locale of locales) expect(Object.keys(read(locale)).sort(), locale).toEqual(keys)
  })
})
