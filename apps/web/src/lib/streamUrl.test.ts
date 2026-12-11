import { describe, expect, it } from 'vitest'

import { isStreamUrl } from './streamUrl'

describe('isStreamUrl', () => {
  it('matches only the DAM stream endpoint', () => {
    expect(isStreamUrl('https://dam.example/api/v1/assets/12/stream')).toBe(true)
    expect(isStreamUrl('/api/v1/assets/12/stream')).toBe(true)
    expect(isStreamUrl('/api/v1/assets/12/stream?st=abc')).toBe(true)
    expect(isStreamUrl('/rails/active_storage/blobs/proxy/x/stream.mp4')).toBe(false)
    expect(isStreamUrl('/api/v1/assets/12/stream_url')).toBe(false)
    expect(isStreamUrl(undefined)).toBe(false)
  })
})
