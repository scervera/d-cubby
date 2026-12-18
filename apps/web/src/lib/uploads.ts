import { isAxiosError } from 'axios'

import { api } from './api'
import { fingerprint, retryDelay } from './guest/uploads'

/**
 * Uploads to the library in pieces (the API's /uploads), so no request is larger than the
 * server's piece_size: Cloudflare's proxy refuses requests over 100 MB. A lost connection or
 * a busy server is retried from what the server already has; the server then adds the file
 * in the background, and this waits until the asset exists.
 */

export interface UploadDetails {
  name?: string
  description?: string
  tagNames?: string[]
  imageWidth?: number
  imageHeight?: number
  collectionId?: number | string
  dropZoneId?: number | string
}

export interface ServerUpload {
  id: number
  status: 'receiving' | 'finishing' | 'done' | 'failed'
  destination: 'server'
  piece_size: number
  byte_size: number
  received_bytes: number
  asset_id: number | null
  error: string | null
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
  ) {
    super(message)
    this.name = 'UploadError'
  }

  /** Worth trying again: no answer, the server or the proxy in front of it is busy or restarting. */
  get temporary() {
    return this.code === 'network' || this.code === 'timeout' || TEMPORARY_STATUSES.includes(this.status)
  }
}

export interface UploadsApi {
  announce(body: Record<string, unknown>): Promise<ServerUpload>
  sendPiece(id: number, offset: number, piece: Blob, onProgress: (loaded: number) => void, signal: AbortSignal): Promise<ServerUpload>
  finish(id: number): Promise<ServerUpload>
  get(id: number): Promise<ServerUpload>
}

function toUploadError(error: unknown): UploadError {
  if (error instanceof UploadError) return error
  if (isAxiosError(error)) {
    if (error.code === 'ERR_CANCELED') return new UploadError('The piece took too long.', 'timeout')
    const response = error.response
    if (!response) return new UploadError(error.message, 'network')
    const data = (response.data ?? {}) as { error?: string; code?: string; received_bytes?: number }
    return new UploadError(data.error || error.message, data.code ?? null, response.status, data.received_bytes ?? null)
  }
  return new UploadError(error instanceof Error ? error.message : String(error), null)
}

async function call<T>(request: () => Promise<{ data: T }>): Promise<T> {
  try {
    return (await request()).data
  } catch (error) {
    throw toUploadError(error)
  }
}

export const uploadsApi: UploadsApi = {
  announce: (body) => call(() => api.post<ServerUpload>('/uploads', { upload: body })),
  sendPiece: (id, offset, piece, onProgress, signal) =>
    call(() =>
      api.put<ServerUpload>(`/uploads/${id}/piece`, piece, {
        params: { offset },
        headers: { 'Content-Type': 'application/octet-stream' },
        onUploadProgress: (event) => onProgress(event.loaded),
        signal,
      }),
    ),
  finish: (id) => call(() => api.post<ServerUpload>(`/uploads/${id}/finish`)),
  get: (id) => call(() => api.get<ServerUpload>(`/uploads/${id}`)),
}

const KB = 1024
const MB = 1024 * KB
export const FIRST_PIECE = 1 * MB
const MIN_PIECE = 256 * KB
/** A piece that hasn't arrived after this long is given up and sent again (Cloudflare waits 100 s). */
const PIECE_TIMEOUT = 120_000

/** Pieces that take one to four seconds, up to the server's piece_size. */
export function nextPieceSize(current: number, elapsedMs: number, max: number): number {
  if (elapsedMs < 1_000) return Math.min(current * 2, max)
  if (elapsedMs > 4_000) return Math.max(Math.floor(current / 2), MIN_PIECE)
  return Math.min(current, max)
}

export type UploadState = 'sending' | 'waiting' | 'finishing'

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

/** Sends one file and returns the new asset's id. Throws an UploadError when it can't. */
export async function uploadInPieces(file: File, details: UploadDetails, options: UploadOptions = {}): Promise<number> {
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
        // A smaller piece is more likely to get through a poor connection.
        if (failure.code === 'network' || failure.code === 'timeout') pieceSize = Math.max(Math.floor(pieceSize / 2), MIN_PIECE)
        options.onState?.('waiting')
        await sleep(delay(tries))
      }
    }
  }

  // The same file into the same place resumes, also after the page was reloaded.
  const clientId = `${await fingerprint(file)}:${details.dropZoneId ?? ''}:${details.collectionId ?? ''}`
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

  options.onState?.('finishing')
  while (upload.status === 'finishing') {
    await sleep(pollInterval)
    upload = await keepTrying(() => client.get(id), 'finishing')
  }
  if (upload.status === 'done' && upload.asset_id) return upload.asset_id
  throw new UploadError(upload.error ?? 'The file could not be added.', 'failed')
}
