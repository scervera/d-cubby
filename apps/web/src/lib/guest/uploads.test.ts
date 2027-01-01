import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

import { GuestApiError, type GuestSubmission } from './api'
import { fingerprint, FIRST_CHUNK, GuestUploader, MAX_CHUNK, nextChunkSize, refusal, type UploadItem } from './uploads'

const file = (contents: string | Uint8Array<ArrayBuffer>, name = 'IMG_1.jpg', type = 'image/jpeg') => new File([contents], name, { type })

/** The guest API, in memory. `fail` is thrown once by the next piece, after `arrives` bytes of it. */
class FakeServer {
  submissions: (GuestSubmission & { data: Uint8Array })[] = []
  fail: { error: GuestApiError; arrives: number } | null = null
  checkResult: 'sent' | 'failed' = 'sent'
  checkError: string | null = null
  announceError: GuestApiError | null = null
  chunks = 0

  announce = async (_token: string, { client_id, filename, byte_size }: { client_id: string; filename: string; byte_size: number }) => {
    if (this.announceError) throw this.announceError
    let submission = this.submissions.find((s) => s.client_id === client_id)
    if (!submission) {
      submission = { id: this.submissions.length + 1, client_id, filename, byte_size, received_bytes: 0, status: 'uploading', error: null, data: new Uint8Array(byte_size) }
      this.submissions.push(submission)
    }
    return { ...submission }
  }

  sendChunk = async (_token: string, id: number, offset: number, body: Blob) => {
    this.chunks++
    const submission = this.submissions[id - 1]
    if (offset !== submission.received_bytes) throw new GuestApiError('wrong_offset', 409, { received_bytes: submission.received_bytes })
    let bytes = new Uint8Array(await body.arrayBuffer())
    const fail = this.fail
    this.fail = null
    if (fail) bytes = bytes.slice(0, fail.arrives)
    submission.data.set(bytes, offset)
    submission.received_bytes += bytes.length
    if (fail) throw fail.error
    if (submission.received_bytes === submission.byte_size) submission.status = 'processing'
    return { ...submission }
  }

  submission = async (_token: string, id: number) => {
    const submission = this.submissions[id - 1]
    if (submission.status === 'processing') Object.assign(submission, { status: this.checkResult, error: this.checkResult === 'failed' ? this.checkError : null })
    return { ...submission }
  }
}

describe('GuestUploader', () => {
  let server: FakeServer
  let items: UploadItem[]
  let seen: string[]
  let signedOut: ReturnType<typeof vi.fn<() => void>>
  let uploader: GuestUploader

  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] })
    server = new FakeServer()
    items = []
    seen = []
    signedOut = vi.fn<() => void>()
    uploader = new GuestUploader({
      api: server,
      token: 'x',
      maxFileSize: 100 * MAX_CHUNK,
      onSignedOut: signedOut,
      onChange: (next) => {
        items = next
        seen.push(...next.map((item) => item.status))
      },
    })
  })
  afterEach(() => {
    uploader.stop()
    vi.useRealTimers()
  })

  const until = (condition: () => boolean) =>
    vi.waitFor(async () => {
      await vi.advanceTimersByTimeAsync(500)
      if (!condition()) throw new Error('not yet')
    }, { timeout: 5000, interval: 1 })
  const allDone = () => items.length > 0 && items.every((item) => item.status === 'sent' || item.status === 'failed')

  it('sends a file in pieces, whole', async () => {
    const contents = new Uint8Array(FIRST_CHUNK * 4).map((_, i) => i % 251)
    uploader.add([file(contents)])
    await until(allDone)
    expect(items).toMatchObject([{ status: 'sent', sentBytes: contents.length }])
    expect(server.chunks).toBeGreaterThan(1)
    expect(Buffer.compare(server.submissions[0].data, contents)).toBe(0)
  })

  it('goes on where the server stopped after the connection drops', async () => {
    const contents = new Uint8Array(FIRST_CHUNK * 3).map((_, i) => i % 13)
    server.fail = { error: new GuestApiError('network', 0), arrives: 1000 }
    uploader.add([file(contents)])
    await until(allDone)
    expect(seen).toContain('paused')
    expect(items).toMatchObject([{ status: 'sent' }])
    expect(Buffer.compare(server.submissions[0].data, contents)).toBe(0)
  })

  it('retries as soon as the connection is back', async () => {
    server.fail = { error: new GuestApiError('network', 0), arrives: 0 }
    uploader.add([file('abc')])
    await vi.waitFor(() => expect(items[0].status).toBe('paused'))
    uploader.resume()
    await vi.waitFor(() => expect(items[0].status).toBe('checking'))
  })

  it('sends a file chosen twice once', async () => {
    uploader.add([file('same'), file('same', 'copy.jpg'), file('other')])
    await until(allDone)
    expect(items.map((item) => item.name)).toEqual(['IMG_1.jpg', 'IMG_1.jpg'])
    expect(server.submissions).toHaveLength(2)
  })

  it("says why the server's check failed", async () => {
    server.checkResult = 'failed'
    server.checkError = 'not_processed'
    uploader.add([file('bad')])
    await until(allDone)
    expect(items).toMatchObject([{ status: 'failed', error: 'not_processed' }])
  })

  it('fails one file without stopping the others, and can retry it', async () => {
    server.checkResult = 'failed'
    uploader.add([file('bad')])
    await until(allDone)
    expect(items).toMatchObject([{ status: 'failed', error: 'refused' }])

    server.checkResult = 'sent'
    server.submissions = []
    uploader.retry(items[0].key)
    uploader.add([file('text', 'notes.txt', 'text/plain'), file('good')])
    await until(allDone)
    expect(items).toMatchObject([{ status: 'sent' }, { status: 'failed', error: 'not_media' }, { status: 'sent' }])
  })

  it('tells the guest when the server is full, instead of waiting', async () => {
    server.announceError = new GuestApiError('server_full', 507)
    uploader.add([file('a')])
    await until(allDone)
    expect(items).toMatchObject([{ status: 'failed', error: 'server_full' }])
  })

  it('stops when the guest is signed out', async () => {
    server.announceError = new GuestApiError('signed_out', 401)
    uploader.add([file('a'), file('b')])
    await vi.waitFor(() => expect(signedOut).toHaveBeenCalledOnce())
  })
})

describe('upload helpers', () => {
  it('fits the piece to the connection', () => {
    expect(nextChunkSize(FIRST_CHUNK, 200)).toBe(FIRST_CHUNK * 2)
    expect(nextChunkSize(MAX_CHUNK, 200)).toBe(MAX_CHUNK)
    expect(nextChunkSize(FIRST_CHUNK, 2000)).toBe(FIRST_CHUNK)
    expect(nextChunkSize(FIRST_CHUNK, 9000)).toBe(FIRST_CHUNK / 2)
  })

  it('identifies a file by its contents, not its name', async () => {
    expect(await fingerprint(file('abc', 'a.jpg'))).toBe(await fingerprint(file('abc', 'b.jpg')))
    expect(await fingerprint(file('abc'))).not.toBe(await fingerprint(file('abd')))
    expect(await fingerprint(file('abc'))).toMatch(/^[0-9a-f]{64}$/)
  })

  it('refuses what the server would refuse', () => {
    expect(refusal({ type: 'video/quicktime', size: 5 }, 10)).toBeNull()
    expect(refusal({ type: '', size: 5 }, 10)).toBeNull()
    expect(refusal({ type: 'image/heic', size: 11 }, 10)).toBe('too_big')
    expect(refusal({ type: 'application/pdf', size: 5 }, 10)).toBe('not_media')
    expect(refusal({ type: 'image/jpeg', size: 0 }, 10)).toBe('empty')
  })
})
