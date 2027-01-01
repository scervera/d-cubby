import { describe, expect, it } from 'vitest'

import { canUpload, hasLocalPreview, isDesignType, typeLabel, UPLOAD_ACCEPT } from './fileTypes'

describe('canUpload', () => {
  it('takes design files by their extension, whatever type the browser reports', () => {
    for (const name of ['Poster.PSD', 'big.psb', 'Logo.ai', 'Logo.eps', 'Book.indd', 'Book.idml', 'Card.pxd', 'Card.pxm']) {
      expect(canUpload({ name, type: '' })).toBe(true)
      expect(canUpload({ name, type: 'application/octet-stream' })).toBe(true)
    }
  })

  it('takes documents by their extension', () => {
    for (const name of ['a.docx', 'a.xlsx', 'a.pptx', 'a.doc', 'a.txt', 'a.epub', 'a.pages', 'a.numbers', 'a.key']) {
      expect(canUpload({ name, type: '' })).toBe(true)
    }
    expect(canUpload({ name: 'a.xlsm', type: '' })).toBe(false)
  })

  it('still goes by type for other files', () => {
    expect(canUpload({ name: 'a.jpg', type: 'image/jpeg' })).toBe(true)
    expect(canUpload({ name: 'a.zip', type: 'application/zip' })).toBe(false)
    expect(canUpload({ name: 'psd', type: '' })).toBe(false)
  })
})

it('offers design files in the file chooser', () => {
  expect(UPLOAD_ACCEPT.split(',')).toEqual(expect.arrayContaining(['image/*', '.docx', '.epub', '.key', '.psd', '.ai', '.indd', '.pxd']))
})

it('draws a local preview only for images the browser can show', () => {
  expect(hasLocalPreview({ name: 'a.png', type: 'image/png' })).toBe(true)
  expect(hasLocalPreview({ name: 'a.psd', type: 'image/vnd.adobe.photoshop' })).toBe(false)
  expect(hasLocalPreview({ name: 'a.pdf', type: 'application/pdf' })).toBe(false)
})

it('names types', () => {
  expect(typeLabel('image/vnd.adobe.photoshop')).toBe('PSD')
  expect(typeLabel('application/vnd.openxmlformats-officedocument.wordprocessingml.document')).toBe('DOCX')
  expect(typeLabel('application/vnd.apple.keynote')).toBe('KEYNOTE')
  expect(typeLabel('image/png')).toBe('PNG')
  expect(typeLabel(undefined)).toBeUndefined()
  expect(isDesignType('application/vnd.apple.pages')).toBe(false)
  expect(isDesignType('image/x-pixelmator')).toBe(true)
  expect(isDesignType('image/png')).toBe(false)
  expect(isDesignType(undefined)).toBe(false)
})
