import { extractAssetFromApiPayload } from '@/components/dashboard/assetUtils'

import { api } from './api'
import { API_ENDPOINTS } from './config'
import type { Asset, AssetPerson } from './dam/types'
import { isDesignFileName } from './fileTypes'

/**
 * Check-out and the version history of documents and design files (the API's
 * Dam::DocumentVersions). Checking a file in is an upload: uploadInPieces with checkIn.
 */
export interface DocumentVersion {
  number: number
  current: boolean
  created_at: string
  /** Who added it; null when their account is gone. */
  user: AssetPerson | null
  note: string | null
  /** The older version this one brought back. */
  restored_from: number | null
  filename: string | null
  content_type: string | null
  byte_size: number | null
  thumbnail_url: string | null
  preview_url: string | null
}

/** A document in the library with the same filename as a file about to be uploaded. */
export interface SameName {
  filename: string
  asset: Asset
}

function toAsset(payload: unknown): Asset {
  const asset = extractAssetFromApiPayload(payload)
  if (!asset) throw new Error('unexpected response')
  return asset
}

export const versionsApi = {
  checkOut: async (assetId: string) => toAsset((await api.post(API_ENDPOINTS.ASSETS.CHECK_OUT(assetId))).data),
  release: async (assetId: string) => toAsset((await api.post(API_ENDPOINTS.ASSETS.RELEASE(assetId))).data),
  /** Newest first. */
  list: async (assetId: string) => (await api.get<{ versions: DocumentVersion[] }>(API_ENDPOINTS.ASSETS.VERSIONS(assetId))).data.versions,
  restore: async (assetId: string, number: number) => toAsset((await api.post(API_ENDPOINTS.ASSETS.RESTORE_VERSION(assetId, number))).data),
  remove: async (assetId: string, number: number) => {
    await api.delete(API_ENDPOINTS.ASSETS.VERSION(assetId, number))
  },
  sameNames: async (filenames: string[]): Promise<SameName[]> => {
    const found: SameName[] = []
    // The server takes 1000 names at a time.
    for (let i = 0; i < filenames.length; i += 1000) {
      const { data } = await api.post<{ documents: { filename: string; asset: unknown }[] }>(API_ENDPOINTS.UPLOADS_SAME_NAMES, {
        filenames: filenames.slice(i, i + 1000),
      })
      found.push(...data.documents.map(({ filename, asset }) => ({ filename, asset: toAsset(asset) })))
    }
    return found
  },
}

/** As the server compares filenames: case doesn't count, nor how accents are encoded (macOS and Windows differ). */
export const filenameKey = (filename: string) => filename.normalize('NFC').toLowerCase()

/** Whether a file with this name can be the document's next version. The server has the last word. */
export function isNameOf(asset: Asset, filename: string): boolean {
  const { filename: original, download_filename: download } = asset.attributes
  const names = [original, download].filter((name): name is string => !!name)
  return names.length === 0 || names.some((name) => filenameKey(name) === filenameKey(filename))
}

/** Photos, video and audio have no versions, so nobody is asked about them. Design files that are images do. */
export const mayHaveVersions = (file: Pick<File, 'name' | 'type'>) =>
  isDesignFileName(file.name) || !/^(image|video|audio)\//.test(file.type)

export const isCheckedOut = (asset: Asset) => Boolean(asset.attributes.checked_out_at)

export const isCheckedOutBy = (asset: Asset, user: { id: number } | null | undefined) =>
  isCheckedOut(asset) && user != null && asset.attributes.checked_out_by?.id === user.id

export const personName = (person: AssetPerson | null | undefined) => person?.name || person?.email || ''

/** The API's error code ("checked_out", "newer_version", ...), from a failed request. */
export function apiErrorCode(error: unknown): string | null {
  return (error as { response?: { data?: { code?: string } } })?.response?.data?.code ?? null
}

/** The server's refusals people can run into, with their message in assets.json (versions.errors). */
const REFUSALS = ['checked_out', 'newer_version', 'filename_mismatch', 'not_versionable', 'invalid_file', 'deleted', 'current_version', 'no_space'] as const

export function refusalKey(code: string | null | undefined): (typeof REFUSALS)[number] | null {
  return REFUSALS.find((known) => known === code) ?? null
}
