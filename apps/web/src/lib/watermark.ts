/**
 * Where the watermark goes on an image: the same arithmetic as the dam gem's
 * Dam::ApplyWatermark (.box, .placement and libvips's thumbnail fit), so the preview in
 * Settings → Organization matches the downloaded file.
 */

export const WATERMARK_POSITIONS = [
  'top_left', 'top_center', 'top_right',
  'middle_left', 'center', 'middle_right',
  'bottom_left', 'bottom_center', 'bottom_right',
] as const

export type WatermarkPosition = (typeof WATERMARK_POSITIONS)[number]

/** Margin from the edges, as a fraction of the image's shorter side. */
export const WATERMARK_MARGIN = 0.03

export interface WatermarkSettings {
  enabled: boolean
  /** Percent, 5–100. */
  opacity: number
  /** Watermark width as a percent of the image width, 5–100. */
  scale: number
  position: WatermarkPosition
  /** The logo is a PNG, JPEG or WebP (SVG can't be drawn on the server). */
  logo_usable: boolean
  /** Enabled, with a usable logo: downloads can be watermarked. */
  available: boolean
}

export interface Rect {
  x: number
  y: number
  width: number
  height: number
}

const margin = (width: number, height: number) => Math.round(Math.min(width, height) * WATERMARK_MARGIN)

/** The watermark's rectangle, in pixels, on an imageWidth × imageHeight image. */
export function watermarkRect(
  image: { width: number; height: number },
  logo: { width: number; height: number },
  { scale, position }: { scale: number; position: WatermarkPosition },
): Rect {
  const m = margin(image.width, image.height)
  const boxWidth = Math.max(Math.round(image.width * (scale / 100)), 1)
  const boxHeight = Math.max(image.height - 2 * m, 1)
  const fit = Math.min(boxWidth / logo.width, boxHeight / logo.height)
  const width = Math.max(Math.round(logo.width * fit), 1)
  const height = Math.max(Math.round(logo.height * fit), 1)

  const [vertical, horizontal] = position === 'center' ? ['middle', 'center'] : position.split('_')
  const x = { left: m, center: Math.floor((image.width - width) / 2), right: image.width - width - m }[horizontal as 'left' | 'center' | 'right']
  const y = { top: m, middle: Math.floor((image.height - height) / 2), bottom: image.height - height - m }[vertical as 'top' | 'middle' | 'bottom']
  const clamp = (value: number, max: number) => Math.min(Math.max(value, 0), Math.max(max, 0))

  return { x: clamp(x, image.width - width), y: clamp(y, image.height - height), width, height }
}
