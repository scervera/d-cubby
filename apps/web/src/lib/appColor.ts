/**
 * The person's colour for dark mode and the glow around thumbnails, kept in this browser
 * (localStorage) like the theme. Light mode always uses the default, Deep teal.
 *
 * The choice reaches the page as --user-* variables on <html>, which only the .dark block of
 * src/app/tokens.css reads, so it can't affect light mode. The colours are derived the same
 * way as in D-cubby for Mac (Sources/Dcubby/Accent.swift).
 */

export const APP_COLOR_KEY = 'appColor'
export const SAVED_COLORS_KEY = 'appColorSaved'
export const THUMB_GLOW_KEY = 'thumbGlow'

export const DEFAULT_APP_COLOR = '#14857A' // palette-ok
export const SAVED_COLORS_LIMIT = 12

/** `key` names the colour in messages (settings.account.darkMode.presets). */
export const COLOR_PRESETS = [
  { key: 'deepTeal', hex: DEFAULT_APP_COLOR },
  { key: 'softerTeal', hex: '#4DB8A8' }, // palette-ok
  { key: 'teal', hex: '#1FB5A8' }, // palette-ok
  { key: 'purple', hex: '#6B29CC' }, // palette-ok
  { key: 'blue', hex: '#2F6BFF' }, // palette-ok
  { key: 'gold', hex: '#FFC65C' }, // palette-ok
  { key: 'rose', hex: '#E0457B' }, // palette-ok
  { key: 'white', hex: '#FFFFFF' }, // palette-ok
] as const

/** Lengths are in the Mac app's points; CSS blur is twice the Mac's shadow radius. */
export interface ThumbGlow {
  on: boolean
  /** Percent. */
  strength: number
  blur: number
  spread: number
  /** Positive is down. */
  offset: number
}

export const DEFAULT_GLOW: ThumbGlow = { on: true, strength: 60, blur: 8, spread: 1, offset: 0 }
export const GLOW_RANGES = { strength: [0, 100], blur: [0, 40], spread: [0, 20], offset: [-16, 16] } as const

/**
 * The --user-* variables for the stored colour and glow (raw localStorage text). null means
 * "not set": the defaults in tokens.css apply.
 *
 * SELF-CONTAINED: the root layout puts this function's source in an inline script that runs
 * before first paint, so it must not use anything from outside its own body.
 */
export function userColorVariables(colorText: string | null, glowText: string | null): Record<string, string | null> {
  type RGB = [number, number, number]
  const WHITE: RGB = [255, 255, 255]
  const BLACK: RGB = [0, 0, 0]
  const DARK_BACKGROUND: RGB = [30, 30, 30]
  const DARK_SURFACE: RGB = [55, 50, 47] // --surface in dark mode
  const mix = (a: RGB, b: RGB, t: number): RGB => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]
  // Halves round down, which gives the same values as the Mac app.
  const hex = (c: RGB) => '#' + c.map((part) => Math.ceil(part - 0.5).toString(16).padStart(2, '0')).join('')
  const linear = (part: number) => (part / 255 <= 0.04045 ? part / 255 / 12.92 : Math.pow((part / 255 + 0.055) / 1.055, 2.4))
  const luminance = (c: RGB) => 0.2126 * linear(c[0]) + 0.7152 * linear(c[1]) + 0.0722 * linear(c[2])
  const contrast = (a: RGB, b: RGB) => {
    const x = luminance(a)
    const y = luminance(b)
    return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
  }

  const variables: Record<string, string | null> = {
    '--user-accent': null,
    '--user-accent-hover': null,
    '--user-accent-text': null,
    '--user-accent-subtle': null,
    '--user-accent-line': null,
    '--user-on-accent': null,
    '--user-glow': null,
    '--user-thumb-glow': null,
  }

  if (colorText && /^#[0-9a-f]{6}$/i.test(colorText) && colorText.toLowerCase() !== '#14857a') { // palette-ok: the default
    const value = parseInt(colorText.slice(1), 16)
    const chosen: RGB = [(value >> 16) & 255, (value >> 8) & 255, value & 255]
    // A colour too dark to see on the dark background is lightened in 5% steps.
    let accent = chosen
    for (let step = 1; step <= 20 && contrast(accent, DARK_BACKGROUND) < 3.5; step++) accent = mix(chosen, WHITE, step / 20)
    const whiteText = contrast(accent, WHITE) >= 3
    variables['--user-accent'] = hex(accent)
    variables['--user-on-accent'] = whiteText ? '#ffffff' : '#04201c' // palette-ok
    variables['--user-accent-hover'] = hex(whiteText ? mix(accent, BLACK, 0.12) : mix(accent, WHITE, 0.15))
    variables['--user-accent-text'] = hex(mix(accent, WHITE, 0.4))
    variables['--user-accent-subtle'] = hex(mix(DARK_SURFACE, accent, 0.14))
    variables['--user-accent-line'] = hex(mix(DARK_SURFACE, accent, 0.25))
    // The glow is the colour as chosen, not the lightened accent.
    variables['--user-glow'] = colorText.toLowerCase()
  }

  let glow: { on?: unknown; strength?: unknown; blur?: unknown; spread?: unknown; offset?: unknown } | null = null
  try {
    glow = glowText ? JSON.parse(glowText) : null
  } catch {}
  if (glow && typeof glow === 'object') {
    const length = (given: unknown, fallback: number, min: number, max: number) =>
      typeof given === 'number' && isFinite(given) ? Math.min(max, Math.max(min, Math.round(given))) : fallback
    const strength = length(glow.strength, 60, 0, 100)
    const blur = length(glow.blur, 8, 0, 40)
    const spread = length(glow.spread, 1, 0, 20)
    const offset = length(glow.offset, 0, -16, 16)
    if (glow.on === false) variables['--user-thumb-glow'] = 'none'
    else if (strength !== 60 || blur !== 8 || spread !== 1 || offset !== 0)
      variables['--user-thumb-glow'] = `0 ${offset}px ${blur * 2}px ${spread}px color-mix(in srgb, var(--glow) ${strength}%, transparent)`
  }
  return variables
}

/** For the root layout's inline script: applies the stored choice before first paint. */
export const APP_COLOR_INIT_SCRIPT = `
(function () {
  try {
    var variables = (${userColorVariables.toString()})(localStorage.getItem('${APP_COLOR_KEY}'), localStorage.getItem('${THUMB_GLOW_KEY}'));
    for (var name in variables) if (variables[name]) document.documentElement.style.setProperty(name, variables[name]);
  } catch (e) {}
})();
`

export function isHexColor(text: string | null | undefined): text is string {
  return !!text && /^#[0-9a-f]{6}$/i.test(text)
}

export function parseSavedColors(text: string | null): string[] {
  const colors = (text ?? '').split(',').filter(isHexColor).map((c) => c.toUpperCase())
  return [...new Set(colors)].slice(0, SAVED_COLORS_LIMIT)
}

/** Puts `hex` first, unless it's a preset or saved already. The oldest drops off at the limit. */
export function addSavedColor(saved: string[], hex: string): string[] {
  const color = hex.toUpperCase()
  if (!isHexColor(color) || saved.includes(color) || COLOR_PRESETS.some((p) => p.hex === color)) return saved
  return [color, ...saved].slice(0, SAVED_COLORS_LIMIT)
}

export function parseGlow(text: string | null): ThumbGlow {
  try {
    const stored = JSON.parse(text ?? '') as Partial<ThumbGlow> | null
    const length = (key: 'strength' | 'blur' | 'spread' | 'offset') => {
      const value = stored?.[key]
      const [min, max] = GLOW_RANGES[key]
      return typeof value === 'number' && Number.isFinite(value) ? Math.min(max, Math.max(min, Math.round(value))) : DEFAULT_GLOW[key]
    }
    return { on: stored?.on !== false, strength: length('strength'), blur: length('blur'), spread: length('spread'), offset: length('offset') }
  } catch {
    return DEFAULT_GLOW
  }
}

/** Shows a choice on the page now. Storing it is separate, so a full or blocked store can't undo it. */
export function applyAppColor(color: string, glow: ThumbGlow) {
  const style = document.documentElement.style
  for (const [name, value] of Object.entries(userColorVariables(color, JSON.stringify(glow)))) {
    if (value === null) style.removeProperty(name)
    else style.setProperty(name, value)
  }
}
