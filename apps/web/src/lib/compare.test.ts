import { describe, expect, it } from 'vitest'

import type { Asset } from '@/lib/dam/types'
import { FIT, clampDivider, clampView, compareFacts, compareImageUrl, panBy, zoomAt } from './compare'

function asset(attributes: Partial<Asset['attributes']>): Asset {
  return {
    id: 'a',
    type: 'asset',
    attributes: { name: 'a.jpg', file_type: 'image/jpeg', file_size: 2048, created_at: '2026-01-01T00:00:00Z', ...attributes },
  }
}

describe('zoom and pan', () => {
  it('zooms around the centre without moving it', () => {
    expect(zoomAt(FIT, 2)).toEqual({ scale: 2, x: 0, y: 0 })
  })

  it('keeps the point under the pointer still', () => {
    const view = zoomAt(FIT, 2, 0.25, -0.25)
    // The point 0.25 right of centre sat at 0.25; after zooming it is still at x + 2 * 0.25.
    expect(view.x + view.scale * 0.25).toBeCloseTo(0.25)
    expect(view.y + view.scale * -0.25).toBeCloseTo(-0.25)
  })

  it('stays between the smallest and largest zoom', () => {
    expect(zoomAt(FIT, 0.5).scale).toBe(1)
    expect(zoomAt({ scale: 6, x: 0, y: 0 }, 4).scale).toBe(8)
  })

  it('returns to the centre when zoomed back out', () => {
    expect(zoomAt({ scale: 2, x: 0.4, y: -0.3 }, 0.5)).toEqual(FIT)
  })

  it("can't pan past the image's edges", () => {
    expect(panBy({ scale: 2, x: 0, y: 0 }, 1, -1)).toEqual({ scale: 2, x: 0.5, y: -0.5 })
    expect(panBy(FIT, 0.2, 0.2)).toEqual(FIT)
    expect(clampView({ scale: 3, x: 2, y: 0 })).toEqual({ scale: 3, x: 1, y: 0 })
  })

  it('keeps the divider on the image', () => {
    expect(clampDivider(-5)).toBe(0)
    expect(clampDivider(42)).toBe(42)
    expect(clampDivider(120)).toBe(100)
  })
})

describe('compareImageUrl', () => {
  const jpeg = asset({ preview_url: '/preview', file_url: '/original' })

  it('shows the preview when fitted and the original when zoomed in', () => {
    expect(compareImageUrl(jpeg, 1)).toBe('/preview')
    expect(compareImageUrl(jpeg, 2)).toBe('/original')
  })

  it("keeps the preview for originals a browser can't show", () => {
    expect(compareImageUrl(asset({ file_type: 'image/heic', preview_url: '/preview', file_url: '/original' }), 4)).toBe('/preview')
  })
})

describe('compareFacts', () => {
  it('marks the facts that differ and leaves out those neither image has', () => {
    const a = asset({
      file_size: 1024,
      image_dimensions: { width: 4000, height: 3000 },
      exif_data: { camera_make: 'Canon', camera_model: 'R5', aperture: 2.8, iso: 100 },
    })
    const b = asset({
      file_size: 1024,
      image_dimensions: { width: 4000, height: 3000 },
      exif_data: { camera_make: 'Canon', camera_model: 'R5', aperture: 4, shutter_speed: '1/250' },
    })
    const rows = Object.fromEntries(compareFacts(a, b).map((row) => [row.key, row]))
    expect(Object.keys(rows)).toEqual(['camera', 'aperture', 'shutter', 'iso', 'dimensions', 'fileSize', 'fileType'])
    expect(rows.camera).toEqual({ key: 'camera', a: 'Canon R5', b: 'Canon R5', differs: false })
    expect(rows.aperture).toMatchObject({ a: 'f/2.8', b: 'f/4', differs: true })
    expect(rows.shutter).toMatchObject({ a: null, b: '1/250s', differs: true })
    expect(rows.dimensions.differs).toBe(false)
  })
})
