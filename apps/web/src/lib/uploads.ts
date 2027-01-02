import axios, { isAxiosError } from 'axios'

import { api } from './api'
import { fileChecksum } from './fileChecksum'
import { fingerprint, retryDelay } from './guest/uploads'

/**
 * Uploads to the library in pieces (the API's /uploads), so no request is larger than the
 * server's piece_size: Cloudflare's proxy refuses requests over 100 MB. The server picks the
 * destination: "server" takes pieces itself; "bucket" (S3 storage) hands out a signed link
 * per part, and the parts go straight into the bucket. A lost connection or a busy server is
 * retried from what has arrived; the server then adds the file in the background, and this
 * waits until the asset exists.
 */

export interface UploadDetails {
  name?: string
  description?: string
  tagNames?: string[]
  imageWidth?: number
  imageHeight?: number
  collectionId?: number | string
  dropZoneId?: number | string
  /** Makes the file the next version of a document instead of an asset of its own. */
  checkIn?: {
    assetId: number | string
    /** What changed. */
    note?: string
    /** The version the sender started from: refused (newer_version) when there's a newer one. */
    baseVersion?: number
  }
}

export interface UploadPart {
  part_number: number
  etag: string
  size?: number
}

export interface ServerUpload {
  id: number
  status: 'receiving' | 'finishing' | 'done' | 'failed'
  destination: 'server' | 'bucket'
  /** server: the largest piece. bucket: the size of every part but the last. */
  piece_size: number
  byte_size: number
  received_bytes: number
  asset_id: number | null
  /** The library already had the file: asset_id is the asset that has it. */
  duplicate: boolean
  /** The document's version the file became, or the one that already had it. */
  version?: number | null
  /** In the answer to announce: the library has a file of this size, so its checksum is worth sending. */
  checksum_wanted?: boolean
  error: string | null
  /** Why a check-in failed (checked_out, newer_version, ...). */
  error_code?: string | null
  /** bucket, while receiving: the parts the bucket has. */
  parts?: UploadPart[]
}

/** Busy, restarting or not reached; 520-524 are Cloudflare's. Not 507: the disk is full. */
const TEMPORARY_STATUSES = [429, 500, 502, 503, 504, 520, 521, 522, 523, 524]

/** What went wrong. `code` is the API's (wrong_offset, too_large, no_space, ...), "network", or "failed". */
export class UploadError extends Error {
  constructor(
    message: string,
    readonly code: string | null,
    readonly status = 0,
    readonly receivedBytes: number | null = null,
    /** The document's latest version, with newer_version. */
    readonly currentVersion: number | null = null,
  ) {
    super(message)
    this.name = 'UploadError'
  }

  /** Worth trying again: no answer, the server or the proxy in front of it is busy or restarting. */
  get temporary() {
    return this.code === 'network' || this.code === 'timeout' || this.code === 'link_expired' || TEMPORARY_STATUSES.includes(this.status)
  }
}

export interface UploadsApi {
  announce(body: Record<string, unknown>): Promise<ServerUpload>
  checksum(id: number, checksum: string): Promise<ServerUpload>
  sendPiece(id: number, offset: number, piece: Blob, onProgress: (loaded: number) => void, signal: AbortSignal): Promise<ServerUpload>
  partUrl(id: number, partNumber: number): Promise<{ url: string }>
  /** PUTs a part to its signed link and returns the bucket's ETag for it. */
  putPart(url: string, part: Blob, onProgress: (loaded: number) => void, signal: AbortSignal): Promise<string>
  finish(id: number, parts?: UploadPart[]): Promise<ServerUpload>
  get(id: number): Promise<ServerUpload>
}

function toUploadError(error: unknown): UploadError {
  if (error instanceof UploadError) return error
  if (isAxiosError(error)) {
    if (error.code === 'ERR_CANCELED' || error.code === 'ECONNABORTED') return new UploadError('The request took too long.', 'timeout')
    const response = error.response
    if (!response) return new UploadError(error.message, 'network')
    const data = (response.data ?? {}) as { error?: string; code?: string; received_bytes?: number; current_version?: number }
    return new UploadError(data.error || error.message, data.code ?? null, response.status, data.received_bytes ?? null, data.current_version ?? null)
  }
  return new UploadError(error instanceof Error ? error.message : String(error), null)
}

/**
 * The upload's other requests are small: one that hasn't been answered after this long is given
 * up and tried again, so a request lost on a stalled connection can't hold up the upload for good.
 */
const REQUEST_TIMEOUT = 30_000

async function call<T>(request: () => Promise<{ data: T }>): Promise<T> {
  try {
    return (await request()).data
  } catch (error) {
    throw toUploadError(error)
  }
}

export const uploadsApi: UploadsApi = {
  checksum: (id, checksum) => call(() => api.post<ServerUpload>(`/uploads/${id}/checksum`, { checksum }, { timeout: REQUEST_TIMEOUT })),
  announce: (body) => call(() => api.post<ServerUpload>('/uploads', { upload: body }, { timeout: REQUEST_TIMEOUT })),
  sendPiece: (id, offset, piece, onProgress, signal) =>
    call(() =>
      api.put<ServerUpload>(`/uploads/${id}/piece`, piece, {
        params: { offset },
        headers: { 'Content-Type': 'application/octet-stream' },
        onUploadProgress: (event) => onProgress(event.loaded),
        signal,
      }),
    ),
  partUrl: (id, partNumber) =>
    call(() => api.post<{ url: string }>(`/uploads/${id}/part_url`, { part_number: partNumber }, { timeout: REQUEST_TIMEOUT })),
  putPart: async (url, part, onProgress, signal) => {
    try {
      // Not through `api`: the link carries its own signature, and the bucket refuses a second one.
      const response = await axios.put(url, part, { onUploadProgress: (event) => onProgress(event.loaded), signal })
      const etag = response.headers['etag'] as string | undefined
      if (!etag) throw new UploadError("The storage bucket didn't say what it received (its CORS rule must expose ETag).", 'no_etag')
      return etag
    } catch (error) {
      // An expired link, or a clock out of step: ask for a new one.
      if (isAxiosError(error) && error.response?.status === 403) throw new UploadError('The upload link expired.', 'link_expired', 403)
      throw toUploadError(error)
    }
  },
  finish: (id, parts) => call(() => api.post<ServerUpload>(`/uploads/${id}/finish`, parts ? { parts } : undefined, { timeout: REQUEST_TIMEOUT })),
  get: (id) => call(() => api.get<ServerUpload>(`/uploads/${id}`, { timeout: REQUEST_TIMEOUT })),
}

const KB = 1024
const MB = 1024 * KB
export const FIRST_PIECE = 1 * MB
const MIN_PIECE = 256 * KB
/** A piece that hasn't arrived after this long is given up and sent again (Cloudflare waits 100 s). */
const PIECE_TIMEOUT = 120_000
/** A bucket part is larger and doesn't pass Cloudflare; its link lasts 15 minutes. */
const PART_TIMEOUT = 600_000

/** Pieces that take one to four seconds, up to the server's piece_size. */
export function nextPieceSize(current: number, elapsedMs: number, max: number): number {
  if (elapsedMs < 1_000) return Math.min(current * 2, max)
  if (elapsedMs > 4_000) return Math.max(Math.floor(current / 2), MIN_PIECE)
  return Math.min(current, max)
}

/** checking: looking whether the library already has the file, before sending it. */
export type UploadState = 'checking' | 'sending' | 'waiting' | 'finishing'

export interface UploadedFile {
  assetId: number
  /** Nothing was stored: the library already had the file, as this asset. */
  duplicate: boolean
  /** The document's version that is this file. */
  version: number | null
}

/** A file that was already in the library, and the asset that has it. */
export interface DuplicateFile {
  name: string
  assetId: number
}

export interface UploadOptions {
  /** Bytes the server has, including the piece on its way. */
  onProgress?: (sentBytes: number) => void
  /** waiting: the connection or the server is down and it will try again by itself. */
  onState?: (state: UploadState) => void
  api?: UploadsApi
  /** Tries after a temporary failure, before giving up (with waits growing up to 30 s). */
  retries?: number
  retryDelay?: (attempt: number) => number
  pollInterval?: number
}

const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms))

/** Waits before trying again, but no longer once the browser says it's back online. */
const waitToRetry = (ms: number) =>
  new Promise<void>((resolve) => {
    const done = () => {
      clearTimeout(timer)
      if (typeof window !== 'undefined') window.removeEventListener('online', done)
      resolve()
    }
    const timer = setTimeout(done, ms)
    if (typeof window !== 'undefined') window.addEventListener('online', done)
  })

/** Sends one file, unless the library has it, and returns its asset. Throws an UploadError when it can't. */
export async function uploadInPieces(file: File, details: UploadDetails, options: UploadOptions = {}): Promise<UploadedFile> {
  const client = options.api ?? uploadsApi
  const retries = options.retries ?? 10
  const delay = options.retryDelay ?? retryDelay
  const pollInterval = options.pollInterval ?? 2_000
  let pieceSize = FIRST_PIECE

  /** Repeats a request after a temporary failure; once it works again, the state is `phase`. */
  const keepTrying = async <T>(attempt: () => Promise<T>, phase: UploadState = 'sending'): Promise<T> => {
    for (let tries = 0; ; tries++) {
      try {
        const result = await attempt()
        if (tries > 0) options.onState?.(phase)
        return result
      } catch (error) {
        const failure = toUploadError(error)
        if (!failure.temporary || tries >= retries) throw failure
        // A 500 is usually a bug on the server, which waiting won't fix: one more try, then say so.
        if (failure.status === 500 && tries >= 1) throw failure
        // A smaller piece is more likely to get through a poor connection.
        if (failure.code === 'network' || failure.code === 'timeout') pieceSize = Math.max(Math.floor(pieceSize / 2), MIN_PIECE)
        options.onState?.('waiting')
        await waitToRetry(delay(tries))
      }
    }
  }

  // The same file into the same place resumes, also after the page was reloaded.
  const clientId = `${await fingerprint(file)}:${details.dropZoneId ?? ''}:${details.collectionId ?? ''}${details.checkIn ? `:v${details.checkIn.assetId}` : ''}`
  let upload = await keepTrying(() =>
    client.announce({
      client_id: clientId,
      filename: file.name,
      byte_size: file.size,
      content_type: file.type || undefined,
      name: details.name,
      description: details.description,
      tag_names: details.tagNames,
      image_width: details.imageWidth,
      image_height: details.imageHeight,
      collection_id: details.collectionId,
      drop_zone_id: details.dropZoneId,
      check_in_asset_id: details.checkIn?.assetId,
      note: details.checkIn?.note || undefined,
      base_version: details.checkIn?.baseVersion,
    }),
  )
  const { id } = upload

  const sendPiece = async (offset: number): Promise<ServerUpload> => {
    const size = Math.min(pieceSize, upload.piece_size)
    const timeout = new AbortController()
    const timer = setTimeout(() => timeout.abort(), PIECE_TIMEOUT)
    const started = Date.now()
    try {
      const answer = await client.sendPiece(id, offset, file.slice(offset, offset + size), (loaded) => options.onProgress?.(offset + loaded), timeout.signal)
      pieceSize = nextPieceSize(size, Date.now() - started, upload.piece_size)
      return answer
    } catch (error) {
      // Part of an interrupted piece arrived: go on from what the server has.
      if (toUploadError(error).code === 'wrong_offset') return client.get(id)
      throw error
    } finally {
      clearTimeout(timer)
    }
  }

  /** Sends the pieces to the server, then finishes. */
  const sendToServer = async () => {
    while (upload.status === 'receiving') {
      if (upload.received_bytes < upload.byte_size) {
        const offset = upload.received_bytes
        options.onProgress?.(offset)
        upload = await keepTrying(() => sendPiece(offset))
        continue
      }
      options.onProgress?.(file.size)
      options.onState?.('finishing')
      try {
        upload = await keepTrying(() => client.finish(id), 'finishing')
      } catch (error) {
        if (toUploadError(error).code !== 'incomplete') throw error
        options.onState?.('sending')
        upload = await keepTrying(() => client.get(id))
      }
    }
  }

  /** Sends each part the bucket doesn't have yet to its own signed link, then finishes. */
  const sendToBucket = async () => {
    const partSize = upload.piece_size
    const count = Math.ceil(file.size / partSize)
    const sizeOf = (n: number) => Math.min(partSize, file.size - (n - 1) * partSize)
    const etags = new Map<number, string>()
    const remember = (parts: UploadPart[] = []) => {
      etags.clear()
      for (const part of parts) if (part.size === undefined || part.size === sizeOf(part.part_number)) etags.set(part.part_number, part.etag)
    }
    remember(upload.parts)

    const sendPart = async (n: number, sentBefore: number): Promise<string> => {
      const { url } = await client.partUrl(id, n)
      const start = (n - 1) * partSize
      const timeout = new AbortController()
      const timer = setTimeout(() => timeout.abort(), PART_TIMEOUT)
      try {
        return await client.putPart(url, file.slice(start, start + sizeOf(n)), (loaded) => options.onProgress?.(sentBefore + loaded), timeout.signal)
      } finally {
        clearTimeout(timer)
      }
    }

    while (upload.status === 'receiving') {
      for (let n = 1; n <= count; n++) {
        if (etags.has(n)) continue
        const sent = [...etags.keys()].reduce((total, k) => total + sizeOf(k), 0)
        options.onProgress?.(sent)
        etags.set(n, await keepTrying(() => sendPart(n, sent)))
      }
      options.onProgress?.(file.size)
      options.onState?.('finishing')
      const parts = [...etags.entries()].sort(([a], [b]) => a - b).map(([part_number, etag]) => ({ part_number, etag }))
      try {
        upload = await keepTrying(() => client.finish(id, parts), 'finishing')
      } catch (error) {
        if (toUploadError(error).code !== 'incomplete') throw error
        // Go on from the parts the bucket has.
        options.onState?.('sending')
        upload = await keepTrying(() => client.get(id))
        remember(upload.parts)
      }
    }
  }

  if (upload.status === 'receiving' && upload.checksum_wanted) {
    options.onState?.('checking')
    try {
      const checksum = await fileChecksum(file)
      upload = await keepTrying(() => client.checksum(id, checksum), 'checking')
    } catch (error) {
      // It only saves sending the file: the server checks again once the file is there.
      console.warn('Could not check whether the file is already in the library', error)
    }
    if (upload.status === 'receiving') options.onState?.('sending')
  }

  if (upload.destination === 'bucket') await sendToBucket()
  else await sendToServer()

  options.onState?.('finishing')
  while (upload.status === 'finishing') {
    await sleep(pollInterval)
    upload = await keepTrying(() => client.get(id), 'finishing')
  }
  if (upload.status === 'done' && upload.asset_id) return { assetId: upload.asset_id, duplicate: upload.duplicate, version: upload.version ?? null }
  throw new UploadError(upload.error ?? 'The file could not be added.', upload.error_code ?? 'failed')
}
