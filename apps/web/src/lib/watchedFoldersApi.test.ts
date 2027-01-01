import { describe, expect, it } from 'vitest'

import { quarantineAdvice } from './watchedFoldersApi'

describe('quarantineAdvice', () => {
  it('depends on the program that can save the document as one file', () => {
    expect(quarantineAdvice({ name: 'Talk.key', kind: 'folder' })).toBe('iwork')
    expect(quarantineAdvice({ name: 'Card.PXM', kind: 'folder' })).toBe('pixelmator')
    expect(quarantineAdvice({ name: 'Card.pxm', kind: 'file' })).toBe('file')
  })
})
