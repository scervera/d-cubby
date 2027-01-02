import { api } from './api'
import { API_ENDPOINTS } from './config'

export type ScanFrequencyUnit = 'minutes' | 'hours' | 'days'
export type DropAccess = 'writers' | 'groups'

export interface WatchedFolder {
  id: number
  name: string
  path: string
  scan_frequency_value: number
  scan_frequency_unit: ScanFrequencyUnit
  scan_frequency_display: string
  active: boolean
  max_file_size_bytes: number
  max_file_size_display: string
  auto_tags: string | null
  auto_tag_names: string[]
  last_scanned_at: string | null
  next_scan_at: string | null
  total_files_found: number
  total_files_processed: number
  total_errors: number
  unread_notifications_count: number
  /** Active, and the path exists and is readable inside the API container. */
  can_scan: boolean
  /** People can drop files into the folder over WebDAV. */
  network_drops: boolean
  /** writers: everyone who can upload; groups: members of drop_group_ids. */
  drop_access: DropAccess
  drop_group_ids: number[]
  /** The folder's part of the WebDAV address; kept when the folder is renamed. */
  dav_slug: string
  /** The WebDAV address to connect to, while network drops are on. */
  dav_url: string | null
  /** Network drops that couldn't be imported and wait in their uploaders' "Not imported" folders. */
  quarantined_count: number
  created_at: string
  updated_at: string
}

export interface FolderScan {
  id: number
  started_at: string
  completed_at: string | null
  files_found: number
  files_processed: number
  files_skipped: number
  errors_count: number
  status: 'running' | 'completed' | 'failed'
  duration: number | null
  error_details: string | null
}

export interface WatchFolderNotification {
  id: number
  type: string
  title: string
  message: string
  file_path: string | null
  metadata: Record<string, unknown> | null
  status: 'unread' | 'read' | 'dismissed'
  time_ago: string
  created_at: string
}

/** A network drop that couldn't be imported. */
export interface QuarantinedDrop {
  id: string
  name: string
  /** folder: a Pages, Numbers, Keynote or Pixelmator document that is a folder. */
  kind: 'folder' | 'file'
  size: number
  dropped_at: string
  watched_folder: { id: number; name: string }
  /** Only in a folder's list; null when the account is gone. */
  dropped_by?: { id: number; name?: string; email?: string } | null
}

/** The user's network drops that the library already had: the latest, and how many in all. */
export interface DuplicateDrops {
  items: {
    id: number
    /** The dropped file's name; the asset may have another. */
    name: string
    asset_id: number
    asset_name: string
    dropped_at: string
  }[]
  total: number
}

export interface WatchedFolderInput {
  name: string
  path: string
  scan_frequency_value: number
  scan_frequency_unit: ScanFrequencyUnit
  max_file_size_bytes: number
  auto_tags: string
  active: boolean
  network_drops: boolean
  drop_access: DropAccess
  drop_group_ids: number[]
}

/** A folder D-cubby can see under a watched-folder root (/watched in Docker). */
export interface WatchedFolderChoice {
  path: string
  /** 1 for a folder attached on the server, 2+ for its subfolders. */
  depth: number
  /** Another watched folder already uses this path. */
  in_use: boolean
}

export interface WatchedFolderChoices {
  roots: string[]
  folders: WatchedFolderChoice[]
  /** The list was cut short; other folders can still be typed. */
  truncated: boolean
}

/** How to make a quarantined drop importable: the message's key under watchedFolders.quarantine. */
export function quarantineAdvice(drop: Pick<QuarantinedDrop, 'name' | 'kind'>): 'pixelmator' | 'iwork' | 'file' {
  if (drop.kind === 'file') return 'file'
  return /\.px[dm]$/i.test(drop.name) ? 'pixelmator' : 'iwork'
}

/** Validation errors come back as `{ errors: [...] }`; other failures as `{ error }`. */
export function watchedFolderErrors(error: unknown, fallback: string): string {
  const data = (error as { response?: { data?: { error?: string; errors?: string[] } } })?.response?.data
  return data?.errors?.join(', ') || data?.error || fallback
}

export const watchedFoldersApi = {
  list: async (): Promise<WatchedFolder[]> => {
    const { data } = await api.get<WatchedFolder[]>(API_ENDPOINTS.WATCHED_FOLDERS.LIST)
    return data
  },

  create: async (input: WatchedFolderInput): Promise<WatchedFolder> => {
    const { data } = await api.post<WatchedFolder>(API_ENDPOINTS.WATCHED_FOLDERS.CREATE, { watched_folder: input })
    return data
  },

  update: async (id: number, input: Partial<WatchedFolderInput>): Promise<WatchedFolder> => {
    const { data } = await api.patch<WatchedFolder>(API_ENDPOINTS.WATCHED_FOLDERS.UPDATE(id), { watched_folder: input })
    return data
  },

  delete: async (id: number): Promise<void> => {
    await api.delete(API_ENDPOINTS.WATCHED_FOLDERS.DELETE(id))
  },

  choices: async (): Promise<WatchedFolderChoices> => {
    const { data } = await api.get<WatchedFolderChoices>(API_ENDPOINTS.WATCHED_FOLDERS.CHOICES)
    return data
  },

  scanNow: async (id: number): Promise<{ message: string }> => {
    const { data } = await api.post<{ message: string }>(API_ENDPOINTS.WATCHED_FOLDERS.SCAN_NOW(id))
    return data
  },

  scanHistory: async (id: number): Promise<FolderScan[]> => {
    const { data } = await api.get<unknown>(API_ENDPOINTS.WATCHED_FOLDERS.SCAN_HISTORY(id))
    return Array.isArray(data) ? (data as FolderScan[]) : []
  },

  /** With a folder, everyone's in it (admins); without, the signed-in user's own. */
  quarantined: async (folderId?: number): Promise<QuarantinedDrop[]> => {
    const { data } = await api.get<{ items: QuarantinedDrop[] }>(API_ENDPOINTS.QUARANTINED_DROPS.LIST, {
      params: { watched_folder_id: folderId },
    })
    return data.items
  },

  deleteQuarantined: async (id: string, folderId?: number): Promise<void> => {
    await api.delete(API_ENDPOINTS.QUARANTINED_DROPS.DELETE(id), { params: { watched_folder_id: folderId } })
  },

  duplicateDrops: async (): Promise<DuplicateDrops> => {
    const { data } = await api.get<DuplicateDrops>(API_ENDPOINTS.DUPLICATE_DROPS)
    return data
  },

  /** Takes them off the list; the library stays as it is. */
  clearDuplicateDrops: async (ids: number[]): Promise<void> => {
    await api.delete(API_ENDPOINTS.DUPLICATE_DROPS, { params: { ids } })
  },

  notifications: async (id: number): Promise<{ notifications: WatchFolderNotification[]; unread_count: number }> => {
    const { data } = await api.get(API_ENDPOINTS.WATCHED_FOLDERS.NOTIFICATIONS(id))
    return data
  },
}
