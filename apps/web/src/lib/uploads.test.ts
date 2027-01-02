import { createHash } from 'node:crypto'

import { describe, expect, it, vi } from 'vitest'

import { FIRST_PIECE, nextPieceSize, UploadError, uploadInPieces, type ServerUpload, type UploadPart, type UploadsApi, type UploadState } from './uploads'

const MB = 1024 * 1024

type FakeUpload = ServerUpload & { clientId: string; data: Uint8Array; body: Record<string, unknown>; bucketParts: Map<number, Uint8Array> }

/**
 * The /uploads API, in memory, and for destination "bucket" the bucket too. `failNext` is
 * thrown once by the next piece or part, after `arrives` bytes of it.
 */
class FakeServer implements UploadsApi {
  constructor(readonly destination: 'server' | 'bucket' = 'server') {}

  uploads: FakeUpload[] = []
  /** Part links handed out, and parts PUT, in order. */
  links: string[] = []
  putParts: number[] = []
  finishedWith: UploadPart[][] = []
  failNext: { error: UploadError; arrives: number } | null = null
  announceError: UploadError | null = null
  finishesAfterPolls = 1
  result: { asset_id: number; version?: number } | { error: string; error_code?: string } = { asset_id: 42 }
  pieces: number[] = []
  polls = 0
  /** Checksums of files the library has, with their assets; a file of any size then wants one. */
  library: Record<string, number> = {}
  checksums: string[] = []
  checksumError: UploadError | null = null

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
                 destination: this.destination, piece_size: this.destination === 'bucket' ? 2 * MB : 8 * MB, byte_size: byteSize,
                 received_bytes: 0, asset_id: null, duplicate: false, error: null, bucketParts: new Map() }
      this.uploads.push(upload)
    }
    return { ...this.view(upload), checksum_wanted: Object.keys(this.library).length > 0 }
  }

  checksum = async (id: number, checksum: string) => {
    if (this.checksumError) throw this.checksumError
    this.checksums.push(checksum)
    const upload = this.uploads[id - 1]
    if (this.library[checksum]) Object.assign(upload, { status: 'done', duplicate: true, asset_id: this.library[checksum] })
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

  partUrl = async (id: number, partNumber: number) => {
    const url = `https://bucket.example/${id}/${partNumber}?link=${this.links.length + 1}`
    this.links.push(url)
    return { url }
  }

  putPart = async (url: string, part: Blob, onProgress: (loaded: number) => void) => {
    const [, id, partNumber] = new URL(url).pathname.split('/').map(Number)
    const upload = this.uploads[id - 1]
    this.putParts.push(partNumber)
    const bytes = new Uint8Array(await part.arrayBuffer())
    const fail = this.failNext
    this.failNext = null
    onProgress(fail ? fail.arrives : bytes.length)
    // A part the bucket didn't get whole isn't there at all.
    if (fail) throw fail.error
    upload.bucketParts.set(partNumber, bytes)
    return `"etag-${partNumber}"`
  }

  finish = async (id: number, parts?: UploadPart[]) => {
    const upload = this.uploads[id - 1]
    if (upload.destination === 'bucket') {
      this.finishedWith.push(parts ?? [])
      const count = Math.ceil(upload.byte_size / upload.piece_size)
      if ((parts ?? []).length !== count) throw new UploadError('incomplete', 'incomplete', 409)
      parts!.forEach(({ part_number }) => upload.data.set(upload.bucketParts.get(part_number)!, (part_number - 1) * upload.piece_size))
    } else if (upload.received_bytes < upload.byte_size) {
      throw new UploadError('incomplete', 'incomplete', 409, upload.received_bytes)
    }
    upload.status = 'finishing'
    return this.view(upload)
  }

  get = async (id: number) => {
    const upload = this.uploads[id - 1]
    if (upload.status === 'finishing' && ++this.polls >= this.finishesAfterPolls) {
      if ('asset_id' in this.result) Object.assign(upload, { status: 'done', asset_id: this.result.asset_id, version: this.result.version })
      else Object.assign(upload, { status: 'failed', error: this.result.error, error_code: this.result.error_code })
    }
    return this.view(upload)
  }

  private view(upload: FakeUpload): ServerUpload {
    const { id, status, destination, piece_size, byte_size, received_bytes, asset_id, duplicate, error, version, error_code } = upload
    if (destination !== 'bucket' || status !== 'receiving') return { id, status, destination, piece_size, byte_size, received_bytes, asset_id, duplicate, error, version, error_code }

    const parts = [...upload.bucketParts.entries()].map(([part_number, bytes]) => ({ part_number, etag: `"etag-${part_number}"`, size: bytes.length }))
    return { id, status, destination, piece_size, byte_size, asset_id, duplicate, error, parts, received_bytes: parts.reduce((total, part) => total + part.size, 0) }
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

describe('a file the library may have', () => {
  // Across a boundary of the chunks the checksum is read in.
  const data = contents(4 * MB + 5)
  const md5 = createHash('md5').update(data).digest('base64')

  it.each(['server', 'bucket'] as const)('isn’t sent to the %s when its checksum is known', async (destination) => {
    const server = new FakeServer(destination)
    server.library = { [md5]: 7 }
    const states: UploadState[] = []
    expect(await uploadInPieces(file(data), {}, { ...fast, api: server, onState: (s) => states.push(s) })).toEqual({ assetId: 7, duplicate: true, version: null })
    expect(server.pieces).toEqual([])
    expect(server.putParts).toEqual([])
    expect(states[0]).toBe('checking')
  })

  it('is sent when its checksum is another, or can’t be checked', async () => {
    for (const checksumError of [null, new UploadError('no', 'failed', 422)]) {
      const server = new FakeServer()
      server.library = { other: 7 }
      server.checksumError = checksumError
      vi.spyOn(console, 'warn').mockImplementation(() => {})
      expect(await uploadInPieces(file(data), {}, { ...fast, api: server })).toEqual({ assetId: 42, duplicate: false, version: null })
      expect(server.checksums).toEqual(checksumError ? [] : [md5])
      expect(sameBytes(server.uploads[0].data, data)).toBe(true)
    }
  })
})

describe('uploadInPieces', () => {
  it('sends a file in pieces, waits for the server to add it, and returns the asset', async () => {
    const server = new FakeServer()
    const data = contents(3 * MB + 5)
    const progress: number[] = []
    const states: UploadState[] = []
    const uploaded = await uploadInPieces(file(data), { name: 'Clip', tagNames: ['Summer'], dropZoneId: 7 },
                                         { ...fast, api: server, onProgress: (sent) => progress.push(sent), onState: (s) => states.push(s) })

    expect(uploaded).toEqual({ assetId: 42, duplicate: false, version: null })
    expect(server.checksums).toEqual([])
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

  it("tries again as soon as the browser is back online, without waiting out the delay", async () => {
    const browser = new EventTarget()
    vi.stubGlobal('window', browser)
    const server = new FakeServer()
    server.announceError = new UploadError('Network Error', 'network')
    const states: UploadState[] = []
    const upload = uploadInPieces(file(contents(10)), {}, {
      api: server, pollInterval: 0, retryDelay: () => 600_000,
      onState: (s) => {
        states.push(s)
        if (s === 'waiting') setTimeout(() => browser.dispatchEvent(new Event('online')), 0)
      },
    })
    try {
      await expect(upload).resolves.toMatchObject({ assetId: 42 })
      expect(states).toContain('waiting')
    } finally {
      vi.unstubAllGlobals()
    }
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

  it('gives up on a server error after one more try, instead of waiting for minutes', async () => {
    const server = new FakeServer()
    let announced = 0
    server.announce = async () => {
      announced += 1
      throw new UploadError('Internal Server Error', null, 500)
    }
    await expect(uploadInPieces(file(contents(10)), {}, { ...fast, api: server })).rejects.toMatchObject({ status: 500 })
    expect(announced).toBe(2)
  })

  it('waits out a busy server, but stops at a refusal', async () => {
    const server = new FakeServer()
    server.announceError = new UploadError('Bad Gateway', null, 502)
    await expect(uploadInPieces(file(contents(10)), {}, { ...fast, api: server })).resolves.toMatchObject({ assetId: 42 })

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

describe('a new version of a document', () => {
  const pdf = () => file(contents(10), 'Brochure.pdf', 'application/pdf')
  const checkIn = { assetId: 9, note: 'New prices', baseVersion: 2 }

  it('is announced with the document, the note and the version it started from', async () => {
    const server = new FakeServer()
    server.result = { asset_id: 9, version: 3 }
    expect(await uploadInPieces(pdf(), { checkIn }, { ...fast, api: server })).toEqual({ assetId: 9, duplicate: false, version: 3 })
    expect(server.uploads[0].body).toMatchObject({ filename: 'Brochure.pdf', check_in_asset_id: 9, note: 'New prices', base_version: 2 })
  })

  it('doesn’t resume an upload of the same file as an asset of its own', async () => {
    const server = new FakeServer()
    await uploadInPieces(pdf(), {}, { ...fast, api: server })
    await uploadInPieces(pdf(), { checkIn }, { ...fast, api: server })
    expect(server.uploads).toHaveLength(2)
  })

  it('says why it was refused, also once the file has arrived', async () => {
    const server = new FakeServer()
    server.announceError = new UploadError('newer', 'newer_version', 409, null, 4)
    await expect(uploadInPieces(pdf(), { checkIn }, { ...fast, api: server })).rejects.toMatchObject({ code: 'newer_version', currentVersion: 4 })

    server.result = { error: 'Someone else has this document checked out.', error_code: 'checked_out' }
    await expect(uploadInPieces(pdf(), { checkIn }, { ...fast, api: server })).rejects.toMatchObject({ code: 'checked_out' })
  })
})

describe('uploadInPieces to the bucket', () => {
  it('sends each part to its own link and finishes with the ETags', async () => {
    const server = new FakeServer('bucket')
    const data = contents(5 * MB + 7)
    const progress: number[] = []
    expect(await uploadInPieces(file(data), {}, { ...fast, api: server, onProgress: (sent) => progress.push(sent) })).toMatchObject({ assetId: 42 })

    expect(sameBytes(server.uploads[0].data, data)).toBe(true)
    expect(server.putParts).toEqual([1, 2, 3])
    expect(server.finishedWith).toEqual([[1, 2, 3].map((n) => ({ part_number: n, etag: `"etag-${n}"` }))])
    expect(progress.at(-1)).toBe(data.length)
  })

  it('sends a lost part again with a new link', async () => {
    const server = new FakeServer('bucket')
    const data = contents(3 * MB)
    server.failNext = { error: new UploadError('The upload link expired.', 'link_expired', 403), arrives: 1000 }
    await uploadInPieces(file(data), {}, { ...fast, api: server })

    expect(server.putParts).toEqual([1, 1, 2])
    expect(new Set(server.links).size).toBe(3)
    expect(sameBytes(server.uploads[0].data, data)).toBe(true)
  })

  it('resumes after a reload, sending only the parts the bucket lacks', async () => {
    const server = new FakeServer('bucket')
    const data = contents(5 * MB)
    // The first try stops for good at part 2.
    const putPart = server.putPart
    server.putPart = async (url: string, part: Blob, onProgress: (loaded: number) => void) => {
      if (url.includes('/2?')) throw new UploadError('Forbidden', 'forbidden', 400)
      return putPart(url, part, onProgress)
    }
    await expect(uploadInPieces(file(data), {}, { ...fast, api: server })).rejects.toThrow('Forbidden')

    server.putPart = putPart
    server.putParts = []
    await uploadInPieces(file(data), {}, { ...fast, api: server })
    expect(server.putParts).toEqual([2, 3])
    expect(sameBytes(server.uploads[0].data, data)).toBe(true)
  })

  it("stops when the bucket doesn't say what it received", async () => {
    const server = new FakeServer('bucket')
    server.putPart = async () => {
      throw new UploadError("The storage bucket didn't say what it received (its CORS rule must expose ETag).", 'no_etag')
    }
    await expect(uploadInPieces(file(contents(10)), {}, { ...fast, api: server })).rejects.toMatchObject({ code: 'no_etag' })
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
