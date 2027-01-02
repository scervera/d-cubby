import { api } from './api'
import { API_ENDPOINTS } from './config'
import type { AssetPerson } from './dam/types'

/** One of several identical files. */
export interface DuplicateAsset {
  id: number
  name: string
  file_type: string | null
  created_at: string
  thumbnail_url?: string | null
  preview_url?: string | null
  user?: AssetPerson | null
  tags?: { id: number; name: string }[]
}

/** Files with the same content. */
export interface DuplicateGroup {
  key: string
  byte_size: number
  count: number
  /** What all copies but one take. */
  extra_bytes: number
  /** Why the group can't be merged (see refusalOf), or null. */
  blocked: string | null
  /** The asset that merging keeps. */
  keep_id: number
  /** The first 20, the one that is kept first. */
  assets: DuplicateAsset[]
}

export interface DuplicatesPage {
  groups: DuplicateGroup[]
  totals: Record<'groups' | 'copies' | 'bytes' | 'mergeable_groups' | 'mergeable_copies' | 'mergeable_bytes', number>
  page: number
  per_page: number
  total_pages: number
  retention_days: number
}

interface Batch {
  groups: number
  copies: number
  bytes: number
  skipped: { key: string; code: string }[]
  next: string | null
}

export interface MergeProgress {
  groups: number
  copies: number
  skipped: number
}

/** The server's reasons not to merge a group, with their message in settings.json (duplicates.refusals). */
const REFUSALS = ['versions', 'checked_out', 'file_missing', 'not_found'] as const

export const refusalOf = (code: string | null | undefined): (typeof REFUSALS)[number] | null => REFUSALS.find((known) => known === code) ?? null

export async function loadDuplicates(page: number): Promise<DuplicatesPage> {
  const { data } = await api.get<DuplicatesPage>(API_ENDPOINTS.DUPLICATES.LIST, { params: { page, per_page: 20 } })
  return data
}

export async function mergeDuplicates(key: string): Promise<{ copies: number; bytes: number }> {
  const { data } = await api.post<{ copies: number; bytes: number }>(API_ENDPOINTS.DUPLICATES.MERGE, { key })
  return data
}

/**
 * Merges every group that can be, a batch per request. `onProgress` gets the running total after
 * each; returning false stops before the next one.
 */
export async function mergeAllDuplicates(onProgress: (done: MergeProgress) => boolean | void): Promise<MergeProgress> {
  let done: MergeProgress = { groups: 0, copies: 0, skipped: 0 }
  let after: string | null = null
  do {
    const { data }: { data: Batch } = await api.post<Batch>(API_ENDPOINTS.DUPLICATES.MERGE, { all: true, after })
    done = { groups: done.groups + data.groups, copies: done.copies + data.copies, skipped: done.skipped + data.skipped.length }
    after = data.next
    if (onProgress(done) === false) break
  } while (after)
  return done
}
