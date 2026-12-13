import { describe, expect, it } from 'vitest'

import { watermarkRect } from './watermark'

// The expectations match the dam gem's spec/services/apply_watermark_spec.rb.
describe('watermarkRect', () => {
  const image = { width: 400, height: 200 }
  const logo = { width: 100, height: 50 }

  it('sizes the logo to scale × the width, a margin from the corner', () => {
    expect(watermarkRect(image, logo, { scale: 25, position: 'bottom_right' })).toEqual({ x: 294, y: 144, width: 100, height: 50 })
    expect(watermarkRect(image, logo, { scale: 25, position: 'top_left' })).toEqual({ x: 6, y: 6, width: 100, height: 50 })
    expect(watermarkRect(image, logo, { scale: 25, position: 'center' })).toEqual({ x: 150, y: 75, width: 100, height: 50 })
    expect(watermarkRect(image, logo, { scale: 25, position: 'bottom_center' })).toEqual({ x: 150, y: 144, width: 100, height: 50 })
  })

  it('shrinks a tall logo to fit the height less the margins', () => {
    expect(watermarkRect({ width: 400, height: 100 }, { width: 50, height: 400 }, { scale: 50, position: 'bottom_right' }))
      .toEqual({ x: 385, y: 3, width: 12, height: 94 })
  })

  it('keeps a full-width logo inside the image', () => {
    expect(watermarkRect(image, { width: 400, height: 40 }, { scale: 100, position: 'bottom_right' }))
      .toEqual({ x: 0, y: 154, width: 400, height: 40 })
  })
})
