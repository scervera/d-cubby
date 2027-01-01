import { describe, expect, it } from 'vitest'

import { pause, runLimited } from './runLimited'

describe('runLimited', () => {
  it('runs every item and sorts them into ok and failed', async () => {
    const result = await runLimited([1, 2, 3, 4], 2, async (n) => {
      if (n % 2 === 0) throw new Error('even')
    })
    expect(result.ok.sort()).toEqual([1, 3])
    expect(result.failed.sort()).toEqual([2, 4])
  })

  it('never runs more than the limit at once', async () => {
    let running = 0
    let most = 0
    await runLimited([1, 2, 3, 4, 5, 6, 7], 3, async () => {
      running += 1
      most = Math.max(most, running)
      await pause(5)
      running -= 1
    })
    expect(most).toBe(3)
  })

  it('handles an empty list', async () => {
    expect(await runLimited([], 4, async () => {})).toEqual({ ok: [], failed: [] })
  })
})
