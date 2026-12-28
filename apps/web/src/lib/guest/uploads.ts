import { GuestApiError, type guestApi } from './api'

export type UploadStatus = 'waiting' | 'sending' | 'paused' | 'checking' | 'sent' | 'failed'

export interface UploadItem {
  key: number
  name: string
  size: number
  sentBytes: number
  status: UploadStatus
  /** Why it failed: an API error code (the server's check gives "not_media" or "not_processed"), "too_big" or "refused". */
  error: string | null
}

type Api = Pick<typeof guestApi, 'announce' | 'sendChunk' | 'submission'>

const KB = 1024
const MB = 1024 * KB
export const FIRST_CHUNK = 512 * KB
export const MAX_CHUNK = 8 * MB // Events::Upload::MAX_CHUNK
const MIN_CHUNK = 128 * KB
/** A piece that stalls this long (the phone slept, the signal dropped) is given up and sent again. */
const CHUNK_TIMEOUT = 90_000
const POLL_INTERVAL = 2_000
const FINGERPRINT_EDGE = 256 * KB

/** Pieces that take one to four seconds: small enough to lose little, large enough to be quick. */
export function nextChunkSize(current: number, elapsedMs: number): number {
  if (elapsedMs < 1_000) return Math.min(current * 2, MAX_CHUNK)
  if (elapsedMs > 4_000) return Math.max(Math.floor(current / 2), MIN_CHUNK)
  return current
}

export const retryDelay = (attempt: number) => Math.min(1_000 * 2 ** attempt, 30_000)

/**
 * The same for the same file, so choosing it again after a reload resumes it, and choosing it
 * twice sends it once. Phones rename files and change their dates, so this goes by size and
 * contents (the start, which holds a photo's date, and the end).
 */
export async function fingerprint(file: Blob): Promise<string> {
  const size = new TextEncoder().encode(`${file.size}:`)
  const head = await file.slice(0, FINGERPRINT_EDGE).arrayBuffer()
  const tail = await file.slice(Math.max(FINGERPRINT_EDGE, file.size - FINGERPRINT_EDGE)).arrayBuffer()
  const digest = await crypto.subtle.digest('SHA-256', await new Blob([size, head, tail]).arrayBuffer())
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, '0')).join('')
}

/** Why a file can't be sent, before trying, or null. The server checks the contents too. */
export function refusal(file: { type: string; size: number }, maxSize: number): string | null {
  // Some browsers give no type for HEIC photos: let the server decide.
  if (file.type && !/^(image|video)\//.test(file.type)) return 'not_media'
  if (file.size === 0) return 'empty'
  return file.size > maxSize ? 'too_big' : null
}

/**
 * Sends files one after another, in pieces. A lost connection pauses it; it goes on by itself
 * from what the server has. Errors that a retry can't fix fail only that file.
 */
export class GuestUploader {
  private items: UploadItem[] = []
  private files = new Map<number, File>()
  private keysByClientId = new Map<string, number>()
  private nextKey = 1
  private running = false
  private stopped = false
  private chunkSize = FIRST_CHUNK
  private wakeUp: (() => void) | null = null

  constructor(
    private readonly options: {
      api: Api
      token: string
      maxFileSize: number
      onChange: (items: UploadItem[]) => void
      /** The event closed or the guest was signed out. */
      onSignedOut: () => void
    },
  ) {}

  add(files: Iterable<File>) {
    for (const file of files) {
      const error = refusal(file, this.options.maxFileSize)
      const key = this.nextKey++
      if (!error) this.files.set(key, file)
      this.items = [...this.items, { key, name: file.name, size: file.size, sentBytes: 0, status: error ? 'failed' : 'waiting', error }]
    }
    this.changed()
    void this.run()
  }

  retry(key: number) {
    if (!this.files.has(key)) return
    this.update(key, { status: 'waiting', error: null, sentBytes: 0 })
    void this.run()
  }

  /** Try again now instead of after the delay: the connection or the page is back. */
  resume = () => this.wakeUp?.()

  stop() {
    this.stopped = true
    this.wakeUp?.()
  }

  private async run() {
    if (this.running) return
    this.running = true
    for (;;) {
      const item = this.items.find((candidate) => candidate.status === 'waiting')
      if (!item || this.stopped) break
      try {
        await this.send(item.key, this.files.get(item.key)!)
      } catch (error) {
        const code = error instanceof GuestApiError ? error.code : 'unreadable'
        if (code === 'signed_out') {
          this.stopped = true
          this.options.onSignedOut()
          break
        }
        this.update(item.key, { status: 'failed', error: code })
      }
    }
    this.running = false
  }

  private async send(key: number, file: File) {
    this.update(key, { status: 'sending' })
    const clientId = await fingerprint(file)
    const twin = this.keysByClientId.get(clientId)
    if (twin !== undefined && twin !== key) {
      const earlier = this.items.find((item) => item.key === twin)
      if (earlier && earlier.status !== 'failed') return this.remove(key)
    }
    this.keysByClientId.set(clientId, key)

    let submission = await this.keepTrying(key, () => this.options.api.announce(this.options.token, { client_id: clientId, filename: file.name || 'photo', byte_size: file.size }))
    while (submission?.status === 'uploading') {
      const { id, received_bytes: offset } = submission
      this.update(key, { sentBytes: offset })
      submission = await this.keepTrying(key, () => this.sendPiece(id, file, offset))
    }
    if (!submission) return // stopped

    this.update(key, { sentBytes: file.size, status: submission.status === 'sent' ? 'sent' : 'checking' })
    if (submission.status === 'failed') throw new GuestApiError(submission.error ?? 'refused', 0)
    // The next file doesn't wait for the server to check this one.
    if (submission.status === 'processing') void this.awaitCheck(key, submission.id)
    else this.files.delete(key)
  }

  private async sendPiece(id: number, file: File, offset: number) {
    const { api, token } = this.options
    const abort = new AbortController()
    const timer = setTimeout(() => abort.abort(), CHUNK_TIMEOUT)
    const started = Date.now()
    try {
      const submission = await api.sendChunk(token, id, offset, file.slice(offset, offset + this.chunkSize), abort.signal)
      this.chunkSize = nextChunkSize(this.chunkSize, Date.now() - started)
      return submission
    } catch (error) {
      if (!(error instanceof GuestApiError)) throw error
      // Part of an interrupted piece arrived: ask where to go on.
      if (error.code === 'wrong_offset') return api.submission(token, id)
      if (error.code === 'network') {
        this.chunkSize = Math.max(Math.floor(this.chunkSize / 2), MIN_CHUNK)
      }
      throw error
    } finally {
      clearTimeout(timer)
    }
  }

  private async awaitCheck(key: number, id: number) {
    for (;;) {
      await this.pause(POLL_INTERVAL, false)
      if (this.stopped) return
      const submission = await this.options.api.submission(this.options.token, id).catch(() => null)
      if (submission?.status === 'sent') {
        this.files.delete(key)
        return this.update(key, { status: 'sent' })
      }
      if (submission?.status === 'failed') return this.update(key, { status: 'failed', error: submission.error ?? 'refused' })
    }
  }

  /** Repeats a request while the connection or the server is down. Null when stopped. */
  private async keepTrying<T>(key: number, attempt: () => Promise<T>): Promise<T | null> {
    for (let tries = 0; !this.stopped; tries++) {
      try {
        const result = await attempt()
        this.update(key, { status: 'sending' })
        return result
      } catch (error) {
        // A full server needs someone to make room: the guest is told, and can try again.
        const temporary =
          error instanceof GuestApiError && error.code !== 'server_full' && (error.code === 'network' || error.status >= 500 || error.status === 429)
        if (!temporary) throw error
        this.update(key, { status: 'paused' })
        await this.pause(retryDelay(tries), true)
      }
    }
    return null
  }

  private pause(ms: number, wakeable: boolean) {
    return new Promise<void>((resolve) => {
      const done = () => {
        clearTimeout(timer)
        if (this.wakeUp === done) this.wakeUp = null
        resolve()
      }
      const timer = setTimeout(done, ms)
      if (wakeable) this.wakeUp = done
    })
  }

  private remove(key: number) {
    this.files.delete(key)
    this.items = this.items.filter((item) => item.key !== key)
    this.changed()
  }

  private update(key: number, change: Partial<UploadItem>) {
    const item = this.items.find((candidate) => candidate.key === key)
    if (!item || (Object.keys(change) as (keyof UploadItem)[]).every((field) => item[field] === change[field])) return
    this.items = this.items.map((candidate) => (candidate.key === key ? { ...candidate, ...change } : candidate))
    this.changed()
  }

  private changed() {
    if (!this.stopped) this.options.onChange(this.items)
  }
}
