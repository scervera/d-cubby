import { describe, expect, it } from 'vitest'

import { FIRST_PIECE, nextPieceSize, UploadError, uploadInPieces, type ServerUpload, type UploadsApi, type UploadState } from './uploads'

const MB = 1024 * 1024

/** The /uploads API, in memory. `failNext` is thrown once by the next piece, after `arrives` bytes of it. */
class FakeServer implements UploadsApi {
  uploads: (ServerUpload & { clientId: string; data: Uint8Array; body: Record<string, unknown> })[] = []
  failNext: { error: UploadError; arrives: number } | null = null
  announceError: UploadError | null = null
  finishesAfterPolls = 1
  result: { asset_id: number } | { error: string } = { asset_id: 42 }
  pieces: number[] = []
  polls = 0

  announce = async (body: Record<string, unknown>) => {
    if (this.announceError) {
      const error = this.announceError
      this.announceError = null
      throw error
    }
    let upload = this.uploads.find((u) => u.clientId === body.client_id)
    if (!upload) {
      const byteSize = body.byte_size as number
      upload = { id: this.uploads.length + 1, clientId: body.client_id as string, body, data: new Uint8Array(byteSize), status: 'receiving',
                 destination: 'server', piece_size: 8 * MB, byte_size: byteSize, received_bytes: 0, asset_id: null, error: null }
      this.uploads.push(upload)
    }
    return this.view(upload)
  }

  sendPiece = async (id: number, offset: number, piece: Blob, onProgress: (loaded: number) => void) => {
    const upload = this.uploads[id - 1]
    if (offset !== upload.received_bytes) throw new UploadError('wrong offset', 'wrong_offset', 409, upload.received_bytes)
    let bytes = new Uint8Array(await piece.arrayBuffer())
    if (bytes.length > upload.piece_size) throw new UploadError('too large', 'too_large', 413)
    this.pieces.push(bytes.length)
    const fail = this.failNext
    this.failNext = null
    if (fail) bytes = bytes.slice(0, fail.arrives)
    upload.data.set(bytes, offset)
    upload.received_bytes += bytes.length
    onProgress(bytes.length)
    if (fail) throw fail.error
    return this.view(upload)
  }

  finish = async (id: number) => {
    const upload = this.uploads[id - 1]
    if (upload.received_bytes < upload.byte_size) throw new UploadError('incomplete', 'incomplete', 409, upload.received_bytes)
    upload.status = 'finishing'
    return this.view(upload)
  }

  get = async (id: number) => {
    const upload = this.uploads[id - 1]
    if (upload.status === 'finishing' && ++this.polls >= this.finishesAfterPolls) {
      if ('asset_id' in this.result) Object.assign(upload, { status: 'done', asset_id: this.result.asset_id })
      else Object.assign(upload, { status: 'failed', error: this.result.error })
    }
    return this.view(upload)
  }

  private view(upload: FakeServer['uploads'][number]): ServerUpload {
    const { id, status, destination, piece_size, byte_size, received_bytes, asset_id, error } = upload
    return { id, status, destination, piece_size, byte_size, received_bytes, asset_id, error }
  }
}

const contents = (size: number) => {
  const data = new Uint8Array(size)
  for (let i = 0; i < size; i++) data[i] = i % 251
  return data
}
const file = (data: Uint8Array<ArrayBuffer>, name = 'Clip.mov', type = 'video/quicktime') => new File([data], name, { type })
const fast = { retryDelay: () => 0, pollInterval: 0 }
/** Deep equality is slow on megabytes; compare the bytes directly. */
const sameBytes = (a: Uint8Array, b: Uint8Array) => a.length === b.length && Buffer.compare(Buffer.from(a), Buffer.from(b)) === 0

describe('uploadInPieces', () => {
  it('sends a file in pieces, waits for the server to add it, and returns the asset', async () => {
    const server = new FakeServer()
    const data = contents(3 * MB + 5)
    const progress: number[] = []
    const states: UploadState[] = []
    const assetId = await uploadInPieces(file(data), { name: 'Clip', tagNames: ['Summer'], dropZoneId: 7 },
                                         { ...fast, api: server, onProgress: (sent) => progress.push(sent), onState: (s) => states.push(s) })

    expect(assetId).toBe(42)
    const [upload] = server.uploads
    expect(sameBytes(upload.data, data)).toBe(true)
    expect(upload.body).toMatchObject({ filename: 'Clip.mov', byte_size: data.length, content_type: 'video/quicktime', name: 'Clip',
                                        tag_names: ['Summer'], drop_zone_id: 7 })
    expect(server.pieces[0]).toBe(FIRST_PIECE)
    expect(progress.at(-1)).toBe(data.length)
    expect(states.at(-1)).toBe('finishing')
  })

  it('goes on from what the server has after a piece is cut off', async () => {
    const server = new FakeServer()
    const data = contents(2 * MB)
    server.failNext = { error: new UploadError('Network Error', 'network'), arrives: 1000 }
    const states: UploadState[] = []
    await uploadInPieces(file(data), {}, { ...fast, api: server, onState: (s) => states.push(s) })

    expect(sameBytes(server.uploads[0].data, data)).toBe(true)
    expect(states).toContain('waiting')
  })

  it('resumes the same file into the same place, and starts over for another place', async () => {
    const server = new FakeServer()
    const data = contents(MB)
    server.failNext = { error: new UploadError('Forbidden', 'forbidden', 403), arrives: 300 }
    await expect(uploadInPieces(file(data), {}, { ...fast, api: server })).rejects.toThrow('Forbidden')

    await uploadInPieces(file(data), {}, { ...fast, api: server })
    expect(server.uploads).toHaveLength(1)
    expect(sameBytes(server.uploads[0].data, data)).toBe(true)

    await uploadInPieces(file(data), { collectionId: 3 }, { ...fast, api: server })
    expect(server.uploads).toHaveLength(2)
  })

  it('waits out a busy server, but stops at a refusal', async () => {
    const server = new FakeServer()
    server.announceError = new UploadError('Bad Gateway', null, 502)
    await expect(uploadInPieces(file(contents(10)), {}, { ...fast, api: server })).resolves.toBe(42)

    server.announceError = new UploadError("The server doesn't have enough free space for this file.", 'no_space', 507)
    await expect(uploadInPieces(file(contents(20)), {}, { ...fast, api: server })).rejects.toMatchObject({ code: 'no_space' })
  })

  it('gives up after the retries', async () => {
    const server = new FakeServer()
    server.sendPiece = async () => {
      throw new UploadError('Network Error', 'network')
    }
    await expect(uploadInPieces(file(contents(10)), {}, { ...fast, api: server, retries: 2 })).rejects.toMatchObject({ code: 'network' })
  })

  it("reports the server's reason when the file can't be added", async () => {
    const server = new FakeServer()
    server.finishesAfterPolls = 3
    server.result = { error: "The file's contents don't match its type. It may be damaged." }
    await expect(uploadInPieces(file(contents(10)), {}, { ...fast, api: server })).rejects.toMatchObject({
      code: 'failed',
      message: "The file's contents don't match its type. It may be damaged.",
    })
    expect(server.polls).toBe(3)
  })
})

describe('nextPieceSize', () => {
  it('grows on a fast connection up to the server limit, and shrinks on a slow one', () => {
    expect(nextPieceSize(MB, 200, 50 * MB)).toBe(2 * MB)
    expect(nextPieceSize(32 * MB, 200, 50 * MB)).toBe(50 * MB)
    expect(nextPieceSize(4 * MB, 2_000, 50 * MB)).toBe(4 * MB)
    expect(nextPieceSize(4 * MB, 9_000, 50 * MB)).toBe(2 * MB)
  })
})
