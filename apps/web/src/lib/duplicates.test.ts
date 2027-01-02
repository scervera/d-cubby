import { beforeEach, describe, expect, it, vi } from 'vitest'

import { api } from './api'
import { mergeAllDuplicates, refusalOf } from './duplicates'

vi.mock('./api', () => ({ api: { post: vi.fn() } }))

const post = vi.mocked(api.post)
const batch = (groups: number, next: string | null, skipped: { key: string; code: string }[] = []) => ({
  data: { groups, copies: groups * 2, bytes: 0, skipped, next },
})

describe('mergeAllDuplicates', () => {
  beforeEach(() => post.mockReset())

  it('goes on from where the last batch ended, and adds them up', async () => {
    post.mockResolvedValueOnce(batch(20, '5:abc', [{ key: '4:x', code: 'checked_out' }])).mockResolvedValueOnce(batch(3, null))
    const seen: number[] = []
    const done = await mergeAllDuplicates(({ groups }) => void seen.push(groups))
    expect(done).toEqual({ groups: 23, copies: 46, skipped: 1 })
    expect(seen).toEqual([20, 23])
    expect(post.mock.calls.map(([, body]) => body)).toEqual([
      { all: true, after: null },
      { all: true, after: '5:abc' },
    ])
  })

  it('stops when told to', async () => {
    post.mockResolvedValue(batch(20, '5:abc'))
    expect(await mergeAllDuplicates(() => false)).toEqual({ groups: 20, copies: 40, skipped: 0 })
    expect(post).toHaveBeenCalledTimes(1)
  })
})

it('knows the server’s reasons, and no others', () => {
  expect(refusalOf('checked_out')).toBe('checked_out')
  expect(refusalOf('something_new')).toBeNull()
  expect(refusalOf(null)).toBeNull()
})
