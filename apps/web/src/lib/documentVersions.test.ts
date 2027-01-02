import { describe, expect, it } from 'vitest'

import type { Asset } from './dam/types'
import { apiErrorCode, isCheckedOutBy, isNameOf, mayHaveVersions, refusalKey } from './documentVersions'

const document = (attributes: Partial<Asset['attributes']>): Asset => ({
  id: '1',
  type: 'asset',
  attributes: { name: 'Brochure', file_type: 'application/pdf', file_size: 1, created_at: '', ...attributes },
})

describe('isNameOf', () => {
  it('takes the original filename or the one downloads get, whatever the case and accents', () => {
    const asset = document({ filename: 'Café.pdf', download_filename: 'Summer.pdf' })
    expect(isNameOf(asset, 'CAFE\u0301.PDF')).toBe(true)
    expect(isNameOf(asset, 'summer.pdf')).toBe(true)
    expect(isNameOf(asset, 'Summer-final.pdf')).toBe(false)
    expect(isNameOf(asset, 'Summer.indd')).toBe(false)
  })

  it('leaves it to the server when the names aren’t known', () => {
    expect(isNameOf(document({}), 'x.pdf')).toBe(true)
  })
})

describe('mayHaveVersions', () => {
  it('is for documents and design files, not for photos, video and audio', () => {
    const names = [['a.pdf', 'application/pdf'], ['a.indd', ''], ['a.psd', 'image/vnd.adobe.photoshop'], ['a.jpg', 'image/jpeg'], ['a.mov', 'video/quicktime'], ['a.mp3', 'audio/mpeg']]
    expect(names.map(([name, type]) => mayHaveVersions({ name, type }))).toEqual([true, true, true, false, false, false])
  })
})

describe('check-outs', () => {
  it('are someone’s own only when the ids match', () => {
    const asset = document({ checked_out_by: { id: 4 }, checked_out_at: '2027-01-01' })
    expect(isCheckedOutBy(asset, { id: 4 })).toBe(true)
    expect(isCheckedOutBy(asset, { id: 5 })).toBe(false)
    expect(isCheckedOutBy(document({}), { id: 4 })).toBe(false)
  })
})

it('reads the API’s error code, and knows which ones have a message', () => {
  expect(refusalKey(apiErrorCode({ response: { data: { code: 'checked_out' } } }))).toBe('checked_out')
  expect(refusalKey('something_else')).toBeNull()
  expect(refusalKey(apiErrorCode(new Error('x')))).toBeNull()
})
