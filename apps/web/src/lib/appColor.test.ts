import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'

import { locales } from '@/i18n/config'
import { COLOR_PRESETS, DEFAULT_GLOW, addSavedColor, parseGlow, parseSavedColors, userColorVariables } from './appColor'

const colors = (hex: string) => {
  const v = userColorVariables(hex, null)
  return [v['--user-accent'], v['--user-on-accent'], v['--user-accent-text']]
}

describe('userColorVariables', () => {
  it.each([
    ['#4DB8A8', '#4db8a8', '#04201c', '#94d4cb'],
    ['#1FB5A8', '#1fb5a8', '#04201c', '#79d3cb'],
    ['#6B29CC', '#905ed9', '#ffffff', '#bc9fe8'],
    ['#2F6BFF', '#2f6bff', '#ffffff', '#82a6ff'],
    ['#FFC65C', '#ffc65c', '#04201c', '#ffdd9d'],
    ['#E0457B', '#e0457b', '#ffffff', '#ec8fb0'],
    ['#FFFFFF', '#ffffff', '#04201c', '#ffffff'],
  ])('matches the Mac app for %s', (hex, ...expected) => {
    expect(colors(hex)).toEqual(expected)
  })

  it('leaves the default colour and anything invalid to tokens.css', () => {
    for (const value of ['#14857A', '#14857a', null, '', 'teal', '#FFF', '#FFFFFF;x', 'url(x)'])
      expect(Object.values(userColorVariables(value, null)).every((v) => v === null), String(value)).toBe(true)
  })

  it('keeps Deep teal in tokens.css, in both themes', () => {
    const css = readFileSync(join(__dirname, '../app/tokens.css'), 'utf8')
    expect(css).toMatch(/--accent: #14857a;/)
    expect(css).toMatch(/--accent: var\(--user-accent, #14857a\);/)
    expect(css).toMatch(/--accent-text: var\(--user-accent-text, #72b6af\);/)
  })

  it('glows in the colour as chosen, not the lightened accent', () => {
    expect(userColorVariables('#6B29CC', null)['--user-glow']).toBe('#6b29cc')
  })

  it('doubles the blur, clamps the lengths and can turn the glow off', () => {
    const glow = (value: unknown) => userColorVariables(null, JSON.stringify(value))['--user-thumb-glow']
    expect(glow(DEFAULT_GLOW)).toBeNull()
    expect(glow({ on: true, blur: 10, spread: 2, offset: -3 })).toContain('0 -3px 20px 2px ')
    expect(glow({ on: true, blur: 999, spread: -5, offset: 99 })).toContain('0 16px 80px 0px ')
    expect(glow({ ...DEFAULT_GLOW, strength: 85 })).toBe('0 0px 16px 1px color-mix(in srgb, var(--glow) 85%, transparent)')
    expect(glow({ ...DEFAULT_GLOW, strength: 400 })).toContain(' 100%,')
    expect(glow({ on: false })).toBe('none')
    expect(userColorVariables(null, '{bad')['--user-thumb-glow']).toBeNull()
  })

  it('works from its source alone, as the inline script runs it', () => {
    const copy = new Function(`return (${userColorVariables.toString()})`)() as typeof userColorVariables
    expect(copy('#6B29CC', '{"on":false}')).toEqual(userColorVariables('#6B29CC', '{"on":false}'))
  })
})

describe('saved colours', () => {
  it('adds new colours first, skips presets and repeats, and keeps 12', () => {
    expect(addSavedColor(['#111111'], '#abcdef')).toEqual(['#ABCDEF', '#111111'])
    expect(addSavedColor(['#111111'], '#111111')).toEqual(['#111111'])
    expect(addSavedColor([], '#6b29cc')).toEqual([])
    const many = Array.from({ length: 12 }, (_, i) => `#0000${String(i + 10)}`)
    expect(addSavedColor(many, '#ABCDEF')).toHaveLength(12)
  })

  it('ignores damaged storage', () => {
    expect(parseSavedColors('#abcdef,nope,,#ABCDEF')).toEqual(['#ABCDEF'])
    expect(parseGlow('{bad')).toEqual(DEFAULT_GLOW)
    expect(parseGlow('null')).toEqual(DEFAULT_GLOW)
    // Saved before strength existed.
    expect(parseGlow('{"on":true,"blur":8,"spread":1,"offset":0}')).toEqual(DEFAULT_GLOW)
    expect(parseGlow('{"blur":99}')).toEqual({ ...DEFAULT_GLOW, blur: 40 })
  })
})

describe('dark mode messages', () => {
  it('are in every language', () => {
    const read = (locale: string) =>
      JSON.parse(readFileSync(join(__dirname, '../../messages', locale, 'settings.json'), 'utf8')).account.darkMode
    const en = read('en')
    expect(Object.keys(en.presets)).toEqual(COLOR_PRESETS.map((p) => p.key))
    for (const locale of locales) {
      expect(Object.keys(read(locale)), locale).toEqual(Object.keys(en))
      expect(Object.keys(read(locale).presets), locale).toEqual(Object.keys(en.presets))
    }
  })
})
