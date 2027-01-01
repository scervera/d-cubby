'use client'

import { useEffect, useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'

import { isEditableImage } from '@/components/dashboard/assetUtils'
import { CheckField, FormError, labelClass } from '@/components/forms/fields'
import { Panel } from '@/components/ui/Panel'
import { Button } from '@/components/ui/Button'
import { api, apiErrorMessage } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'
import type { Asset } from '@/lib/dam/types'
import { toast } from '@/lib/toast'
import { WATERMARK_POSITIONS, watermarkRect, type WatermarkPosition, type WatermarkSettings } from '@/lib/watermark'

interface Size {
  width: number
  height: number
}

interface Sample {
  id: string
  url: string | null
  name: string
}

/** Stand-in when the library has no images yet: a plain 3:2 surface. */
const PLAIN_SAMPLE: Sample = { id: 'plain', url: null, name: '' }
const PLAIN_SIZE: Size = { width: 1500, height: 1000 }

/** Up to five recent images from the library, to preview the watermark on. */
function useSampleImages(): Sample[] {
  const [samples, setSamples] = useState<Sample[]>([])
  useEffect(() => {
    api
      .get(API_ENDPOINTS.ASSETS.LIST, { params: { per_page: 40 } })
      .then(({ data }) => {
        const assets: Asset[] = data?.data ?? []
        setSamples(
          assets
            .filter((a) => isEditableImage(a) && (a.attributes.preview_url || a.attributes.thumbnail_url))
            .slice(0, 5)
            .map((a) => ({ id: String(a.id), url: a.attributes.preview_url || a.attributes.thumbnail_url || null, name: a.attributes.name })),
        )
      })
      .catch(() => setSamples([]))
  }, [])
  return samples
}

function RangeField({ label, value, onChange, min, max }: { label: string; value: number; onChange: (v: number) => void; min: number; max: number }) {
  return (
    <label className="block">
      <span className={`${labelClass} flex justify-between`}>
        {label}
        <span className="tabular-nums text-muted">{value}%</span>
      </span>
      <input type="range" min={min} max={max} step={1} value={value} onChange={(e) => onChange(Number(e.target.value))} className="w-full accent-accent" />
    </label>
  )
}

/** Settings → Organization → Watermark: the logo stamped on "Download with watermark". */
export default function WatermarkPanel({
  logoUrl,
  settings,
  onSaved,
}: {
  logoUrl: string | null
  settings: WatermarkSettings
  onSaved: (data: unknown) => Promise<void>
}) {
  const t = useTranslations('settings.organization.watermark')
  const [enabled, setEnabled] = useState(settings.enabled)
  const [opacity, setOpacity] = useState(settings.opacity)
  const [scale, setScale] = useState(settings.scale)
  const [position, setPosition] = useState<WatermarkPosition>(settings.position)
  const [error, setError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)

  const samples = useSampleImages()
  const [sampleId, setSampleId] = useState<string | null>(null)
  const sample = samples.find((s) => s.id === sampleId) ?? samples[0] ?? PLAIN_SAMPLE
  const [sampleSize, setSampleSize] = useState<{ id: string; size: Size } | null>(null)
  const imageSize = sample.url ? (sampleSize?.id === sample.id ? sampleSize.size : null) : PLAIN_SIZE
  const [logoSize, setLogoSize] = useState<Size | null>(null)

  const dirty = enabled !== settings.enabled || opacity !== settings.opacity || scale !== settings.scale || position !== settings.position
  const usable = !!logoUrl && settings.logo_usable

  const onSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    setSaving(true)
    try {
      const { data } = await api.patch(API_ENDPOINTS.ORGANIZATION, {
        organization: { watermark_enabled: enabled, watermark_opacity: opacity, watermark_scale: scale, watermark_position: position },
      })
      await onSaved(data)
      toast.success(t('saved'))
    } catch (err) {
      setError(apiErrorMessage(err, t('saveFailed')))
    } finally {
      setSaving(false)
    }
  }

  const rect = imageSize && logoSize ? watermarkRect(imageSize, logoSize, { scale, position }) : null

  return (
    <Panel title={t('title')} description={t('description')}>
      {!usable ? (
        <p className="text-sm text-muted">{logoUrl ? t('svgLogo') : t('noLogo')}</p>
      ) : (
        <form onSubmit={onSubmit} className="grid gap-6 lg:grid-cols-[minmax(0,20rem)_minmax(0,1fr)]">
          <div className="space-y-5">
            <FormError message={error} />
            <CheckField label={t('enable')} hint={t('enableHint')} checked={enabled} onChange={(e) => setEnabled(e.target.checked)} />

            <fieldset>
              <legend className={labelClass}>{t('position')}</legend>
              <div className="grid w-fit grid-cols-3 gap-1 rounded-control bg-sunken p-1">
                {WATERMARK_POSITIONS.map((p) => (
                  <button
                    key={p}
                    type="button"
                    aria-pressed={p === position}
                    aria-label={t(`positions.${p}`)}
                    title={t(`positions.${p}`)}
                    onClick={() => setPosition(p)}
                    className={`flex h-9 w-9 items-center justify-center rounded-thumb transition-colors duration-100 ${
                      p === position ? 'bg-accent text-on-accent' : 'text-subtle hover:bg-hover hover:text-fg'
                    }`}
                  >
                    <span className="h-2 w-2 rounded-full bg-current" aria-hidden />
                  </button>
                ))}
              </div>
            </fieldset>

            <RangeField label={t('size')} value={scale} onChange={setScale} min={5} max={100} />
            <RangeField label={t('opacity')} value={opacity} onChange={setOpacity} min={5} max={100} />

            <Button type="submit" loading={saving} disabled={!dirty}>{t('save')}</Button>
          </div>

          <div className="min-w-0 space-y-3">
            <span className={labelClass}>{t('preview')}</span>
            <div className="flex justify-center overflow-hidden rounded-control border bg-sunken">
              {/* The overlay covers exactly the image, so percentages of it are percentages of the file. */}
              <div className={`relative ${sample.url ? '' : 'w-full'}`}>
                {sample.url ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img
                    key={sample.id}
                    src={sample.url}
                    alt={sample.name}
                    className="block max-h-96 max-w-full"
                    onLoad={(e) => setSampleSize({ id: sample.id, size: { width: e.currentTarget.naturalWidth, height: e.currentTarget.naturalHeight } })}
                  />
                ) : (
                  <div className="flex aspect-[3/2] w-full items-center justify-center text-xs text-subtle">{t('noSamples')}</div>
                )}
                {imageSize && (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img
                    src={logoUrl ?? undefined}
                    alt=""
                    onLoad={(e) => setLogoSize({ width: e.currentTarget.naturalWidth, height: e.currentTarget.naturalHeight })}
                    className="pointer-events-none absolute"
                    style={
                      rect
                        ? {
                            left: `${(rect.x / imageSize.width) * 100}%`,
                            top: `${(rect.y / imageSize.height) * 100}%`,
                            width: `${(rect.width / imageSize.width) * 100}%`,
                            height: `${(rect.height / imageSize.height) * 100}%`,
                            opacity: opacity / 100,
                          }
                        : { visibility: 'hidden' }
                    }
                  />
                )}
              </div>
            </div>
            {samples.length > 1 && (
              <div className="flex flex-wrap gap-2" role="group" aria-label={t('sampleImages')}>
                {samples.map((s) => (
                  <button
                    key={s.id}
                    type="button"
                    aria-pressed={s.id === sample.id}
                    title={s.name}
                    onClick={() => setSampleId(s.id)}
                    className={`h-12 w-12 overflow-hidden rounded-thumb ${s.id === sample.id ? 'outline-2 outline-offset-2 outline-accent' : 'opacity-70 hover:opacity-100'}`}
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={s.url ?? ''} alt={s.name} className="h-full w-full object-cover" />
                  </button>
                ))}
              </div>
            )}
            <p className="text-xs text-subtle">{t('previewHint')}</p>
          </div>
        </form>
      )}
    </Panel>
  )
}
