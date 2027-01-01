/**
 * Runs fn for each item, at most `limit` at a time, and reports which succeeded and which
 * failed (a rejected promise). Used by the selection bar, which calls the per-asset API.
 */
export async function runLimited<T>(
  items: T[],
  limit: number,
  fn: (item: T) => Promise<unknown>,
): Promise<{ ok: T[]; failed: T[] }> {
  const ok: T[] = []
  const failed: T[] = []
  let next = 0
  const worker = async () => {
    while (next < items.length) {
      const item = items[next++]
      try {
        await fn(item)
        ok.push(item)
      } catch {
        failed.push(item)
      }
    }
  }
  await Promise.all(Array.from({ length: Math.max(1, Math.min(limit, items.length)) }, worker))
  return { ok, failed }
}

export const pause = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))
