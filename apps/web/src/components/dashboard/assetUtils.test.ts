import { describe, expect, it } from 'vitest'

import type { Asset } from '@/lib/dam/types'
import { downloadUrlDragData, extractAssetFromApiPayload, formatFileSize, getAssetTags, withUploaderId } from './assetUtils'

const base: Asset = { id: '1', type: 'asset', attributes: { name: 'a.png', file_type: 'image/png', file_size: 10, created_at: '2026-01-01' } }

describe('assetUtils', () => {
  it('resolves tag references against included, deduplicated', () => {
    const asset: Asset = {
      ...base,
      relationships: { tags: { data: [{ id: 5, type: 'tag' }, { id: 5, type: 'tag' }] } },
      included: [{ id: 5, type: 'tag', name: 'beach' }],
    }
    expect(getAssetTags(asset).map((t) => t.name)).toEqual(['beach'])
  })

  it('keeps flat tags as they are', () => {
    expect(getAssetTags({ ...base, relationships: { tags: { data: [{ id: 1, name: 'sky' }] } } })[0].name).toBe('sky')
    expect(getAssetTags(base)).toEqual([])
  })

  it('normalizes the flat show payload', () => {
    const asset = extractAssetFromApiPayload({ id: 7, name: 'x.jpg', content_type: 'image/jpeg', image_width: 4, image_height: 3, included: [] })
    expect(asset).toMatchObject({ id: '7', attributes: { name: 'x.jpg', file_type: 'image/jpeg', image_dimensions: { width: 4, height: 3 } } })
  })

  it('keeps who has a document checked out, and what its download is called', () => {
    const attributes = { version: 3, versionable: true, download_filename: 'Brochure.indd', checked_out_by: { id: 4, name: 'Ana' }, checked_out_at: '2027-01-01', checked_out_version: 2 }
    expect(extractAssetFromApiPayload({ id: 7, name: 'Brochure', ...attributes })?.attributes).toMatchObject(attributes)
    expect(extractAssetFromApiPayload({ id: 7, name: 'x.jpg' })?.attributes).toMatchObject({ version: 1, versionable: false, checked_out_by: null })
  })

  it('keeps the checksum and size that tell whether a file is already there', () => {
    const attributes = { checksum: 'kAFQmDzST7DWlj99KOF/cg==', byte_size: 614 }
    expect(extractAssetFromApiPayload({ id: 7, name: 'Menu.pdf', ...attributes })?.attributes).toMatchObject(attributes)
  })

  it('takes the uploader id from the serialized user', () => {
    expect(extractAssetFromApiPayload({ id: 1, name: 'a', user: { id: 9, name: 'Ed' } })?.attributes.user_id).toBe(9)
    expect(
      extractAssetFromApiPayload({ data: { id: 2, type: 'asset', attributes: { name: 'b' }, relationships: { user: { data: { id: 4 } } } } })
        ?.attributes.user_id,
    ).toBe(4)
  })

  it('normalizes a JSON:API payload', () => {
    const asset = extractAssetFromApiPayload({ data: { id: 8, type: 'asset', attributes: { name: 'y' } }, included: [{ id: 1 }] })
    expect(asset?.id).toBe('8')
    expect(asset?.included).toHaveLength(1)
  })

  it('fills user_id for list items from the user relationship', () => {
    expect(withUploaderId({ ...base, relationships: { user: { data: { id: '5' } } } }).attributes.user_id).toBe(5)
    expect(withUploaderId({ ...base, attributes: { ...base.attributes, user_id: 2 } }).attributes.user_id).toBe(2)
  })

  it('formats sizes', () => {
    expect(formatFileSize(0)).toBe('0 Bytes')
    expect(formatFileSize(1536)).toBe('1.5 KB')
  })

  it('builds DownloadURL drag data from the signed file URL only', () => {
    const origin = 'https://dam.example'
    const withFile = (file_url?: string, name = 'clip: final/v2.mov'): Asset => ({
      ...base,
      attributes: { ...base.attributes, name, file_type: 'video/quicktime', file_url },
    })
    expect(downloadUrlDragData(withFile('/rails/active_storage/blobs/proxy/abc/clip.mov'), origin)).toBe(
      'video/quicktime:clip_ final_v2.mov:https://dam.example/rails/active_storage/blobs/proxy/abc/clip.mov?disposition=attachment',
    )
    expect(downloadUrlDragData(withFile(undefined), origin)).toBeNull()
    expect(downloadUrlDragData(withFile('https://dam.example/api/v1/assets/1/stream'), origin)).toBeNull()
  })
})
