/**
 * Pure rules for the compare view: one zoom and pan shared by both images, and the rows of
 * details shown under them.
 */

import type { Asset } from '@/lib/dam/types'
import { designTypeLabel } from '@/lib/fileTypes'
import { formatBytes, formatPhotoTime, formatShutterSpeed } from '@/lib/format'

/**
 * Zoom and pan of an image pane. `x` and `y` are the offset of the image's centre from the
 * pane's centre, as fractions of the pane's size, so both panes stay in step when they differ
 * in pixels (side by side).
 */
export interface View {
  scale: number
  x: number
  y: number
}

export const MIN_SCALE = 1
export const MAX_SCALE = 8
/** From this zoom the original file is shown instead of the preview. */
export const FULL_RESOLUTION_SCALE = 1.5

export const FIT: View = { scale: 1, x: 0, y: 0 }

/** Keeps the image covering the pane: it can't be panned past its edges. */
export function clampView(view: View): View {
  const scale = Math.min(MAX_SCALE, Math.max(MIN_SCALE, view.scale))
  const limit = (scale - 1) / 2
  // "+ 0" turns -0 into 0.
  const clamp = (n: number) => Math.min(limit, Math.max(-limit, n)) + 0
  return { scale, x: clamp(view.x), y: clamp(view.y) }
}

/**
 * Zooms by `factor`, keeping the point under the pointer still. `px` and `py` are that point
 * relative to the pane's centre, as fractions of its size (-0.5 to 0.5). Leave them out to
 * zoom around the centre.
 */
export function zoomAt(view: View, factor: number, px = 0, py = 0): View {
  const scale = Math.min(MAX_SCALE, Math.max(MIN_SCALE, view.scale * factor))
  const ratio = scale / view.scale
  return clampView({ scale, x: px - (px - view.x) * ratio, y: py - (py - view.y) * ratio })
}

/** Moves the image by a distance given as fractions of the pane's size. */
export function panBy(view: View, dx: number, dy: number): View {
  return clampView({ ...view, x: view.x + dx, y: view.y + dy })
}

/** Where the wipe divider sits, as a percentage of the width (0–100). */
export function clampDivider(percent: number): number {
  return Math.min(100, Math.max(0, percent))
}

/** Image types every browser can show, so the original can be used when zoomed in. */
const DISPLAYABLE = new Set(['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/avif'])

/** The preview for the fitted view; the original once zoomed in, if a browser can show it. */
export function compareImageUrl(asset: Asset, scale: number): string | null {
  const a = asset.attributes
  const preview = a.preview_url || a.thumbnail_url || a.file_url || null
  if (scale >= FULL_RESOLUTION_SCALE && a.file_url && DISPLAYABLE.has(a.file_type?.toLowerCase())) return a.file_url
  return preview
}

export type FactKey =
  | 'dateTaken'
  | 'camera'
  | 'lens'
  | 'aperture'
  | 'shutter'
  | 'iso'
  | 'focalLength'
  | 'dimensions'
  | 'fileSize'
  | 'fileType'

export interface FactRow {
  key: FactKey
  a: string | null
  b: string | null
  /** Both have a value and the values aren't the same, or only one has one. */
  differs: boolean
}

/** The facts shown for one image; null where it has none. */
export function assetFacts(asset: Asset, locale?: string): Record<FactKey, string | null> {
  const attrs = asset.attributes
  const exif = attrs.exif_data ?? {}
  const camera = [exif.camera_make, exif.camera_model].filter(Boolean).join(' ')
  const size = attrs.byte_size || attrs.file_size
  return {
    dateTaken: exif.date_taken ? formatPhotoTime(exif.date_taken, locale) : null,
    camera: camera || null,
    lens: exif.lens_model || null,
    aperture: exif.aperture ? `f/${exif.aperture}` : null,
    shutter: exif.shutter_speed ? formatShutterSpeed(exif.shutter_speed) : null,
    iso: exif.iso ? String(exif.iso) : null,
    focalLength: exif.focal_length ? `${exif.focal_length}mm` : null,
    dimensions: attrs.image_dimensions ? `${attrs.image_dimensions.width} × ${attrs.image_dimensions.height}` : null,
    fileSize: size ? formatBytes(size) : null,
    fileType: designTypeLabel(attrs.file_type) || attrs.file_type?.split('/')[1]?.toUpperCase() || null,
  }
}

const ORDER: FactKey[] = ['dateTaken', 'camera', 'lens', 'aperture', 'shutter', 'iso', 'focalLength', 'dimensions', 'fileSize', 'fileType']

/** Rows for the details table: a fact neither image has is left out. */
export function compareFacts(a: Asset, b: Asset, locale?: string): FactRow[] {
  const factsA = assetFacts(a, locale)
  const factsB = assetFacts(b, locale)
  return ORDER.filter((key) => factsA[key] !== null || factsB[key] !== null).map((key) => ({
    key,
    a: factsA[key],
    b: factsB[key],
    differs: factsA[key] !== factsB[key],
  }))
}
