import { describe, expect, it } from 'vitest'

import { formatBytes, formatPhotoTime } from './format'

describe('formatBytes', () => {
  it('formats binary units', () => {
    expect(formatBytes(0)).toBe('0 B')
    expect(formatBytes(512)).toBe('512 B')
    expect(formatBytes(1536)).toBe('1.5 KB')
    expect(formatBytes(25 * 1024 ** 3)).toBe('25 GB')
  })
})

describe('formatPhotoTime', () => {
  it('shows the time where the photo was taken, whatever its zone', () => {
    for (const zone of [' +0100', ' -0930', ' +0000', '']) {
      expect(formatPhotoTime(`2026-01-02 10:26:05${zone}`, 'en-US').replace(/\s/g, ' ')).toBe('1/2/2026, 10:26:05 AM')
    }
  })

  it('reads the EXIF date format and returns anything else unchanged', () => {
    expect(formatPhotoTime('2026:03:08 02:30:00', 'en-GB')).toBe('08/03/2026, 02:30:00')
    expect(formatPhotoTime('unknown')).toBe('unknown')
  })
})
