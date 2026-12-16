'use client'

import { useEffect, useState } from 'react'
import { useTranslations } from 'next-intl'
import { PhotoIcon } from '@heroicons/react/24/outline'
import { XMarkIcon } from '@heroicons/react/20/solid'

import { CheckField, hintClass, labelClass } from '@/components/forms/fields'
import Badge from '@/components/ui/Badge'
import { Button, buttonClass } from '@/components/ui/Button'
import { Panel } from '@/components/ui/Panel'
import {
  APP_COLOR_KEY,
  COLOR_PRESETS,
  DEFAULT_APP_COLOR,
  DEFAULT_GLOW,
  GLOW_RANGES,
  SAVED_COLORS_KEY,
  THUMB_GLOW_KEY,
  addSavedColor,
  applyAppColor,
  isHexColor,
  parseGlow,
  parseSavedColors,
  type ThumbGlow,
} from '@/lib/appColor'

function store(key: string, value: string) {
  try {
    localStorage.setItem(key, value)
  } catch {
    // Private windows can refuse storage; the choice then lasts until the page is reloaded.
  }
}

function Swatch({ hex, label, selected, onClick }: { hex: string; label: string; selected: boolean; onClick: () => void }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={label}
      aria-pressed={selected}
      title={label}
      className={`h-7 w-7 rounded-full border border-line-strong ${selected ? 'outline-2 outline-offset-2 outline-fg' : ''}`}
      style={{ backgroundColor: hex }}
    />
  )
}

/** The app's colour and the glow around thumbnails in dark mode. Kept in this browser, and applied at once. */
export default function DarkModePanel() {
  const t = useTranslations('settings.account.darkMode')
  const [color, setColor] = useState<string>(DEFAULT_APP_COLOR)
  const [glow, setGlow] = useState<ThumbGlow>(DEFAULT_GLOW)
  const [saved, setSaved] = useState<string[]>([])

  useEffect(() => {
    try {
      const stored = localStorage.getItem(APP_COLOR_KEY)
      if (isHexColor(stored)) setColor(stored.toUpperCase())
      setGlow(parseGlow(localStorage.getItem(THUMB_GLOW_KEY)))
      setSaved(parseSavedColors(localStorage.getItem(SAVED_COLORS_KEY)))
    } catch {}
  }, [])

  const update = (nextColor: string, nextGlow: ThumbGlow) => {
    setColor(nextColor)
    setGlow(nextGlow)
    applyAppColor(nextColor, nextGlow)
    store(APP_COLOR_KEY, nextColor)
    store(THUMB_GLOW_KEY, JSON.stringify(nextGlow))
  }
  const pick = (hex: string) => update(hex.toUpperCase(), glow)
  const updateSaved = (next: string[]) => {
    setSaved(next)
    store(SAVED_COLORS_KEY, next.join(','))
  }

  const canSave = addSavedColor(saved, color) !== saved
  const isDefault =
    color === DEFAULT_APP_COLOR && (Object.keys(DEFAULT_GLOW) as (keyof ThumbGlow)[]).every((key) => glow[key] === DEFAULT_GLOW[key])

  return (
    <Panel
      title={t('title')}
      description={t('description')}
      actions={
        <Button variant="secondary" size="sm" disabled={isDefault} onClick={() => update(DEFAULT_APP_COLOR, DEFAULT_GLOW)}>
          {t('reset')}
        </Button>
      }
    >
      <div className="grid gap-6 lg:grid-cols-2">
        <div className="max-w-lg space-y-5">
          <div role="group" aria-labelledby="app-color-label">
            <div id="app-color-label" className={labelClass}>{t('color')}</div>
            <div className="flex flex-wrap items-center gap-3 py-1">
              {COLOR_PRESETS.map((preset) => (
                <Swatch key={preset.key} hex={preset.hex} label={t(`presets.${preset.key}`)} selected={color === preset.hex} onClick={() => pick(preset.hex)} />
              ))}
            </div>
            <div className="mt-3 flex flex-wrap items-center gap-2">
              <input
                type="color"
                value={color.toLowerCase()}
                onChange={(e) => pick(e.target.value)}
                aria-label={t('custom')}
                title={t('custom')}
                className="h-9 w-12 shrink-0 cursor-pointer rounded-control border border-line-strong bg-surface p-0.5"
              />
              <span className="font-mono text-sm text-muted">{color}</span>
              <Button variant="secondary" size="sm" disabled={!canSave} onClick={() => updateSaved(addSavedColor(saved, color))}>
                {t('saveColor')}
              </Button>
            </div>
          </div>

          <div role="group" aria-labelledby="saved-colors-label">
            <div id="saved-colors-label" className={labelClass}>{t('saved')}</div>
            {saved.length === 0 ? (
              <p className={hintClass}>{t('savedEmpty')}</p>
            ) : (
              <ul className="flex flex-wrap gap-3 py-1">
                {saved.map((hex) => (
                  <li key={hex} className="flex items-center gap-1">
                    <Swatch hex={hex} label={hex} selected={color === hex} onClick={() => pick(hex)} />
                    <button
                      type="button"
                      onClick={() => updateSaved(saved.filter((c) => c !== hex))}
                      aria-label={t('removeColor', { color: hex })}
                      title={t('removeColor', { color: hex })}
                      className="flex h-6 w-6 items-center justify-center rounded-full text-subtle hover:bg-hover hover:text-fg"
                    >
                      <XMarkIcon className="h-4 w-4" aria-hidden />
                    </button>
                  </li>
                ))}
              </ul>
            )}
          </div>

          <div className="space-y-3">
            <CheckField label={t('glow')} checked={glow.on} onChange={(e) => update(color, { ...glow, on: e.target.checked })} />
            {(['strength', 'blur', 'spread', 'offset'] as const).map((key) => (
              <label key={key} className={`flex items-center gap-3 text-sm ${glow.on ? 'text-fg' : 'text-subtle'}`}>
                <span className="w-28 shrink-0">{t(key)}</span>
                <input
                  type="range"
                  min={GLOW_RANGES[key][0]}
                  max={GLOW_RANGES[key][1]}
                  step={1}
                  value={glow[key]}
                  disabled={!glow.on}
                  onChange={(e) => update(color, { ...glow, [key]: Number(e.target.value) })}
                  className="min-w-0 flex-1"
                />
                <span className="w-10 shrink-0 text-right text-muted tabular-nums">{key === 'strength' ? `${glow[key]}%` : glow[key]}</span>
              </label>
            ))}
          </div>
        </div>

        {/* Dark in both themes, as the class sets the tokens for what's inside it. */}
        <div aria-hidden className="dark isolate flex min-h-56 flex-col items-center justify-center gap-8 overflow-hidden rounded-card border bg-canvas p-8 text-fg">
          <div className="flex gap-[26px]">
            {[0, 1, 2].map((i) => (
              <div key={i} className="thumb-shadow flex h-20 w-20 items-center justify-center rounded-tile bg-raised text-subtle">
                <PhotoIcon className="h-7 w-7" />
              </div>
            ))}
          </div>
          <div className="flex items-center gap-3">
            <span className={buttonClass({ variant: 'primary', size: 'sm' })}>{t('previewButton')}</span>
            <Badge tone="accent">{t('previewTag')}</Badge>
          </div>
        </div>
      </div>
    </Panel>
  )
}
