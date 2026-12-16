import { describe, expect, it } from 'vitest'

import { formatBytes, formatPhotoTime, formatShutterSpeed } from './format'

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

describe('formatShutterSpeed', () => {
  it('reads fractions and numbers', () => {
    expect(formatShutterSpeed('1/120')).toBe('1/120s')
    expect(formatShutterSpeed('10/1200')).toBe('1/120s')
    expect(formatShutterSpeed(0.008)).toBe('1/125s')
    expect(formatShutterSpeed(0.5)).toBe('0.5s')
    expect(formatShutterSpeed('2/1')).toBe('2s')
    expect(formatShutterSpeed(30)).toBe('30s')
  })

  it('returns anything else unchanged', () => {
    expect(formatShutterSpeed('Bulb')).toBe('Bulb')
    expect(formatShutterSpeed('1/0')).toBe('1/0')
  })
})
