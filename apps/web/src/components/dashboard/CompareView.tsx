'use client'

import { useEffect, useMemo, useRef, useState, type MouseEvent as ReactMouseEvent, type PointerEvent as ReactPointerEvent, type ReactNode } from 'react'
import { useLocale, useTranslations } from 'next-intl'
import {
  ArrowsRightLeftIcon,
  ChevronDownIcon,
  ChevronUpIcon,
  MagnifyingGlassMinusIcon,
  MagnifyingGlassPlusIcon,
  XMarkIcon,
} from '@heroicons/react/24/outline'

import Modal from '@/components/ui/Modal'
import SegmentedControl from '@/components/ui/SegmentedControl'
import { Button, IconButton } from '@/components/ui/Button'
import type { Asset } from '@/lib/dam/types'
import { FIT, MAX_SCALE, MIN_SCALE, clampDivider, compareFacts, compareImageUrl, panBy, zoomAt, type FactKey, type View } from '@/lib/compare'

type Mode = 'slider' | 'side'

const ZOOM_STEP = 1.5
const DIVIDER_STEP = 5

interface CompareViewProps {
  assets: [Asset, Asset]
  onClose: () => void
  /** Opens an image's details over the compare view. */
  onOpen: (asset: Asset) => void
  /** Another dialog is open on top: the keys wait. */
  paused?: boolean
}

function isTyping(target: EventTarget | null): boolean {
  return target instanceof HTMLElement && (target.isContentEditable || ['INPUT', 'TEXTAREA', 'SELECT'].includes(target.tagName))
}

/**
 * Two images full screen: a wipe slider over both, or side by side, with one zoom and pan for
 * both and their details underneath, the differences marked.
 */
export default function CompareView({ assets, onClose, onOpen, paused }: CompareViewProps) {
  const t = useTranslations('assets.compare')
  const tAssets = useTranslations('assets')
  const tCommon = useTranslations('common')
  const locale = useLocale()

  const [mode, setMode] = useState<Mode>('slider')
  const [view, setView] = useState<View>(FIT)
  const [divider, setDivider] = useState(50)
  const [swapped, setSwapped] = useState(false)
  const [showDetails, setShowDetails] = useState(true)
  const [a, b] = swapped ? [assets[1], assets[0]] : assets

  const stageRef = useRef<HTMLDivElement>(null)
  const drag = useRef<{ kind: 'pan' | 'divider'; x: number; y: number; rect: DOMRect } | null>(null)

  const rows = useMemo(() => compareFacts(a, b, locale), [a, b, locale])

  useEffect(() => {
    if (paused) return
    const onKey = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey || isTyping(e.target)) return
      const step = e.shiftKey ? 1 : DIVIDER_STEP
      switch (e.key) {
        case 's':
        case 'S':
          setMode((m) => (m === 'slider' ? 'side' : 'slider'))
          break
        case 'ArrowLeft':
          if (mode !== 'slider') return
          setDivider((d) => clampDivider(d - step))
          break
        case 'ArrowRight':
          if (mode !== 'slider') return
          setDivider((d) => clampDivider(d + step))
          break
        case '+':
        case '=':
          setView((v) => zoomAt(v, ZOOM_STEP))
          break
        case '-':
          setView((v) => zoomAt(v, 1 / ZOOM_STEP))
          break
        case '0':
          setView(FIT)
          break
        default:
          return
      }
      e.preventDefault()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [paused, mode])

  // Wheel and trackpad pinch zoom. React's wheel listener is passive, and a pinch must be
  // stopped from zooming the page, so this one is added by hand.
  useEffect(() => {
    const stage = stageRef.current
    if (!stage) return
    const onWheel = (e: WheelEvent) => {
      const pane = (e.target as HTMLElement).closest<HTMLElement>('[data-pane]')
      if (!pane) return
      e.preventDefault()
      const rect = pane.getBoundingClientRect()
      const px = (e.clientX - rect.left) / rect.width - 0.5
      const py = (e.clientY - rect.top) / rect.height - 0.5
      // Pinches arrive as small deltas with ctrlKey set; scale them up to feel the same.
      const factor = Math.exp(-e.deltaY * (e.ctrlKey ? 0.01 : 0.002))
      setView((v) => zoomAt(v, factor, px, py))
    }
    stage.addEventListener('wheel', onWheel, { passive: false })
    return () => stage.removeEventListener('wheel', onWheel)
  }, [])

  const onPointerDown = (e: ReactPointerEvent<HTMLDivElement>) => {
    if (e.button !== 0) return
    const rect = e.currentTarget.getBoundingClientRect()
    const onHandle = (e.target as HTMLElement).closest('[data-divider]') !== null
    // Fitted, a drag in the slider moves the divider; zoomed in, it pans (the handle still moves the divider).
    const kind = mode === 'slider' && (onHandle || view.scale <= MIN_SCALE) ? 'divider' : view.scale > MIN_SCALE ? 'pan' : null
    if (!kind) return
    e.currentTarget.setPointerCapture(e.pointerId)
    drag.current = { kind, x: e.clientX, y: e.clientY, rect }
    if (kind === 'divider') setDivider(clampDivider(((e.clientX - rect.left) / rect.width) * 100))
  }

  const onPointerMove = (e: ReactPointerEvent<HTMLDivElement>) => {
    const d = drag.current
    if (!d) return
    if (d.kind === 'divider') {
      setDivider(clampDivider(((e.clientX - d.rect.left) / d.rect.width) * 100))
    } else {
      const dx = (e.clientX - d.x) / d.rect.width
      const dy = (e.clientY - d.y) / d.rect.height
      setView((v) => panBy(v, dx, dy))
    }
    d.x = e.clientX
    d.y = e.clientY
  }

  const endDrag = () => {
    drag.current = null
  }

  const onDoubleClick = (e: ReactMouseEvent<HTMLDivElement>) => {
    if ((e.target as HTMLElement).closest('[data-divider]')) return
    if (view.scale > MIN_SCALE) {
      setView(FIT)
      return
    }
    const rect = e.currentTarget.getBoundingClientRect()
    setView(zoomAt(view, 2, (e.clientX - rect.left) / rect.width - 0.5, (e.clientY - rect.top) / rect.height - 0.5))
  }

  const paneHandlers = {
    'data-pane': true,
    onPointerDown,
    onPointerMove,
    onPointerUp: endDrag,
    onPointerCancel: endDrag,
    onDoubleClick,
  }
  const paneCursor = view.scale > MIN_SCALE ? 'cursor-grab active:cursor-grabbing' : mode === 'slider' ? 'cursor-ew-resize' : ''

  const factLabel: Record<FactKey, string> = {
    dateTaken: tAssets('details.exif.dateTaken'),
    camera: tAssets('details.exif.camera'),
    lens: tAssets('details.exif.lens'),
    aperture: tAssets('details.exif.aperture'),
    shutter: tAssets('details.exif.shutter'),
    iso: tAssets('details.exif.iso'),
    focalLength: tAssets('details.exif.focalLength'),
    dimensions: tAssets('details.exif.imageResolution'),
    fileSize: tAssets('details.fileSize'),
    fileType: tAssets('details.fileType'),
  }

  return (
    <Modal bare title={t('title')} onClose={onClose}>
      <div className="flex h-full w-full flex-col bg-canvas">
        <div className="flex shrink-0 flex-wrap items-center gap-2 border-b border-line bg-raised py-2 pr-2 pl-4">
          <h2 className="mr-auto text-base font-semibold text-fg">{t('title')}</h2>
          <SegmentedControl
            label={t('viewLabel')}
            value={mode}
            onChange={setMode}
            segments={[
              { value: 'slider', label: t('slider') },
              { value: 'side', label: t('sideBySide') },
            ]}
          />
          <div className="flex items-center gap-1">
            <IconButton aria-label={t('zoomOut')} title={t('zoomOut')} onClick={() => setView((v) => zoomAt(v, 1 / ZOOM_STEP))} disabled={view.scale <= MIN_SCALE}>
              <MagnifyingGlassMinusIcon className="h-5 w-5" aria-hidden />
            </IconButton>
            <Button variant="ghost" size="sm" onClick={() => setView(FIT)} title={t('fit')} className="w-14 tabular-nums">
              {Math.round(view.scale * 100)}%
            </Button>
            <IconButton aria-label={t('zoomIn')} title={t('zoomIn')} onClick={() => setView((v) => zoomAt(v, ZOOM_STEP))} disabled={view.scale >= MAX_SCALE}>
              <MagnifyingGlassPlusIcon className="h-5 w-5" aria-hidden />
            </IconButton>
          </div>
          <IconButton aria-label={t('swap')} title={t('swap')} onClick={() => setSwapped((s) => !s)}>
            <ArrowsRightLeftIcon className="h-5 w-5" aria-hidden />
          </IconButton>
          <IconButton aria-label={tCommon('close')} title={tCommon('close')} onClick={onClose}>
            <XMarkIcon className="h-5 w-5" aria-hidden />
          </IconButton>
        </div>

        <div ref={stageRef} className="relative min-h-0 flex-1">
          {mode === 'slider' ? (
            <div {...paneHandlers} className={`absolute inset-0 touch-none overflow-hidden bg-sunken select-none ${paneCursor}`}>
              <ImageLayer asset={a} view={view} />
              {/* Opaque, so the first image never shows through the second one's margins. */}
              <div className="absolute inset-0 bg-sunken" style={{ clipPath: `inset(0 0 0 ${divider}%)` }}>
                <ImageLayer asset={b} view={view} />
              </div>
              <div data-divider className="absolute inset-y-0 w-0 cursor-ew-resize" style={{ left: `${divider}%` }}>
                <div className="absolute inset-y-0 -left-px w-0.5 bg-on-scrim shadow-overlay" />
                <div
                  role="slider"
                  tabIndex={0}
                  aria-label={t('divider')}
                  aria-valuemin={0}
                  aria-valuemax={100}
                  aria-valuenow={Math.round(divider)}
                  className="absolute top-1/2 -left-4 flex h-8 w-8 -translate-y-1/2 items-center justify-center rounded-full border border-line bg-raised text-fg shadow-overlay"
                >
                  <ArrowsRightLeftIcon className="h-4 w-4" aria-hidden />
                </div>
              </div>
              <PaneLabel side="left">{a.attributes.name}</PaneLabel>
              <PaneLabel side="right">{b.attributes.name}</PaneLabel>
            </div>
          ) : (
            <div className="absolute inset-0 grid grid-cols-1 grid-rows-2 gap-px bg-line sm:grid-cols-2 sm:grid-rows-1">
              {[a, b].map((asset) => (
                <div key={asset.id} {...paneHandlers} className={`relative touch-none overflow-hidden bg-sunken select-none ${paneCursor}`}>
                  <ImageLayer asset={asset} view={view} />
                  <PaneLabel side="left">{asset.attributes.name}</PaneLabel>
                </div>
              ))}
            </div>
          )}
        </div>

        <div className="shrink-0 border-t border-line bg-raised">
          <div className="flex items-center gap-2 px-4 py-1.5">
            <Button variant="ghost" size="sm" onClick={() => setShowDetails((s) => !s)} aria-expanded={showDetails}>
              {showDetails ? <ChevronDownIcon className="h-4 w-4" aria-hidden /> : <ChevronUpIcon className="h-4 w-4" aria-hidden />}
              {t('details')}
            </Button>
            <p className="ml-auto hidden text-xs text-muted md:block">{t(mode === 'slider' ? 'keysSlider' : 'keysSide')}</p>
          </div>
          {showDetails && (
            <div className="max-h-[32vh] overflow-auto px-4 pb-3">
              <table className="w-full table-fixed text-sm">
                <thead>
                  <tr className="border-b border-line text-left">
                    <th className="w-36 py-1.5 pr-3 font-normal text-muted">
                      <span className="sr-only">{t('detail')}</span>
                    </th>
                    {[a, b].map((asset) => (
                      <th key={asset.id} className="py-1.5 pr-3 font-medium text-fg">
                        <div className="flex min-w-0 items-center gap-2">
                          <span className="truncate" title={asset.attributes.name}>
                            {asset.attributes.name}
                          </span>
                          <Button variant="ghost" size="sm" onClick={() => onOpen(asset)} className="shrink-0">
                            {t('open')}
                          </Button>
                        </div>
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {rows.map((row) => (
                    <tr key={row.key} className={`border-b border-line last:border-b-0 ${row.differs ? 'bg-accent-subtle' : ''}`}>
                      <th scope="row" className="py-1.5 pr-3 pl-1 text-left font-normal text-muted">
                        {/* Some labels are shared with the details view, which ends them with a colon. */}
                        {factLabel[row.key].replace(/:\s*$/, '')}
                        {row.differs && <span className="sr-only"> ({t('differs')})</span>}
                      </th>
                      <td className={`truncate py-1.5 pr-3 ${row.differs ? 'font-medium text-fg' : 'text-muted'}`}>{row.a ?? '—'}</td>
                      <td className={`truncate py-1.5 pr-3 ${row.differs ? 'font-medium text-fg' : 'text-muted'}`}>{row.b ?? '—'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </div>
    </Modal>
  )
}

function ImageLayer({ asset, view }: { asset: Asset; view: View }) {
  const tAssets = useTranslations('assets')
  const src = compareImageUrl(asset, view.scale)
  const [failed, setFailed] = useState<string | null>(null)
  // The original didn't load: stay on the preview.
  const shown = failed === src ? compareImageUrl(asset, 1) : src
  return (
    <div
      className="absolute inset-0 will-change-transform"
      style={{ transform: `translate(${view.x * 100}%, ${view.y * 100}%) scale(${view.scale})` }}
    >
      {shown && (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={shown}
          alt={tAssets('viewer.fullSizePreviewAlt')}
          draggable={false}
          onError={() => setFailed(src)}
          className="h-full w-full object-contain"
        />
      )}
    </div>
  )
}

function PaneLabel({ side, children }: { side: 'left' | 'right'; children: ReactNode }) {
  return (
    <div
      className={`pointer-events-none absolute top-3 max-w-[45%] truncate rounded-full bg-scrim px-3 py-1 text-xs text-on-scrim ${side === 'left' ? 'left-3' : 'right-3'}`}
    >
      {children}
    </div>
  )
}
