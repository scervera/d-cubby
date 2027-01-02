/**
 * API endpoints, relative to the api client's base URL (/api/v1). Never prefix them with
 * /api/v1 again.
 */
export const API_ENDPOINTS = {
  // Host app (D-cubby)
  CONFIG: '/config',
  SETUP: '/setup',
  AUTH: {
    LOGIN: '/auth/login',
    LOGOUT: '/auth/logout',
    FORGOT_PASSWORD: '/auth/password/forgot',
    RESET_PASSWORD: '/auth/password/reset',
    ACCEPT_INVITATION: '/auth/invitation/accept',
    INVITATION: '/auth/invitation',
  },
  USERS: {
    ME: '/users/me',
    LIST: '/users',
    CREATE: '/users',
    UPDATE: (id: number | string) => `/users/${id}`,
    RESET_PASSWORD: (id: number | string) => `/users/${id}/reset_password`,
  },
  ORGANIZATION: '/organization',
  DASHBOARD_STATS: '/dashboard/stats',
  SYSTEM: {
    STATUS: '/system/status',
    CHECK: (name: string) => `/system/checks/${name}`,
  },
  // Passwords for Finder, Windows Explorer and Cyberduck (WebDAV drop folders)
  APP_PASSWORDS: {
    LIST: '/app_passwords',
    CREATE: '/app_passwords',
    REVOKE: (id: number | string) => `/app_passwords/${id}`,
  },
  BACKUPS: {
    SHOW: '/backups',
    CREATE: '/backups',
    SCHEDULE: '/backups/schedule',
  },

  // Events that guests send photos and videos to
  EVENTS: {
    LIST: '/events',
    SHOW: (id: number | string) => `/events/${id}`,
    PUBLISH: (id: number | string) => `/events/${id}/publish`,
    CLOSE: (id: number | string) => `/events/${id}/close`,
    INVITATIONS: (id: number | string) => `/events/${id}/invitations`,
    GUESTS: (id: number | string) => `/events/${id}/guests`,
    GUEST: (id: number | string, guestId: number) => `/events/${id}/guests/${guestId}`,
    SUBMISSIONS: (id: number | string) => `/events/${id}/submissions`,
    SUBMISSION: (id: number) => `/event_submissions/${id}`,
    REVIEW: (id: number, action: 'approve' | 'reject' | 'restore') => `/event_submissions/${id}/${action}`,
    SUBMITTER: (assetId: number | string) => `/assets/${assetId}/submitter`,
  },

  // Desktop sync (the dam-sync gem; only when config.features.desktop_sync is on)
  DEVICES: {
    LIST: '/sync/devices',
    REVOKE: (id: number | string) => `/sync/devices/${id}`,
  },

  // DAM (the dam gem)
  ASSETS: {
    LIST: '/assets',
    CREATE: '/assets',
    SHOW: (id: string | number) => `/assets/${id}`,
    UPDATE: (id: string | number) => `/assets/${id}`,
    DELETE: (id: string | number) => `/assets/${id}`,
    RECYCLE_BIN: '/assets/recycle_bin',
    RESTORE: (id: string | number) => `/assets/${id}/restore`,
    PURGE: (id: string | number) => `/assets/${id}/purge`,
    ADD_TAG: (id: string | number) => `/assets/${id}/add_tag`,
    REMOVE_TAG: (id: string | number) => `/assets/${id}/remove_tag`,
    AUTO_TAG: (id: string | number) => `/assets/${id}/auto_tag`,
    DETECT_FACES: (id: string | number) => `/assets/${id}/detect_faces`,
    FACES: (id: string | number) => `/assets/${id}/faces`,
    SEARCH: '/assets/search',
    DERIVATIVES: (id: string | number) => `/assets/${id}/derivatives`,
    LINEAGE: (id: string | number) => `/assets/${id}/lineage`,
    STREAM: (id: string | number) => `/assets/${id}/stream`,
    STREAM_URL: (id: string | number) => `/assets/${id}/stream_url`,
    CHECK_OUT: (id: string | number) => `/assets/${id}/check_out`,
    RELEASE: (id: string | number) => `/assets/${id}/release`,
    VERSIONS: (id: string | number) => `/assets/${id}/versions`,
    VERSION: (id: string | number, number: number) => `/assets/${id}/versions/${number}`,
    RESTORE_VERSION: (id: string | number, number: number) => `/assets/${id}/versions/${number}/restore`,
    WATERMARKED: (id: string | number) => `/assets/${id}/watermarked`,
    POSTER_FRAME: (id: string | number) => `/assets/${id}/generate_poster_frame`,
  },
  /** Which documents have these filenames, to ask whether a file is a new version. */
  UPLOADS_SAME_NAMES: '/uploads/same_names',
  COLLECTIONS: {
    LIST: '/collections',
    CREATE: '/collections',
    SHOW: (id: string | number) => `/collections/${id}`,
    UPDATE: (id: string | number) => `/collections/${id}`,
    DELETE: (id: string | number) => `/collections/${id}`,
    ADD_ASSET: (id: string | number) => `/collections/${id}/add_asset`,
    REMOVE_ASSET: (id: string | number) => `/collections/${id}/remove_asset`,
    PUBLIC: '/collections/public_collections',
  },
  WATCHED_FOLDERS: {
    LIST: '/watched_folders',
    CREATE: '/watched_folders',
    SHOW: (id: string | number) => `/watched_folders/${id}`,
    UPDATE: (id: string | number) => `/watched_folders/${id}`,
    DELETE: (id: string | number) => `/watched_folders/${id}`,
    SCAN_NOW: (id: string | number) => `/watched_folders/${id}/scan_now`,
    SCAN_HISTORY: (id: string | number) => `/watched_folders/${id}/scan_history`,
    NOTIFICATIONS: (id: string | number) => `/watched_folders/${id}/notifications`,
    /** Folders the form can pick from (a D-cubby endpoint, not the dam gem's). */
    CHOICES: '/watched_folder_choices',
  },
  /** Network drops that couldn't be imported. */
  QUARANTINED_DROPS: {
    LIST: '/quarantined_drops',
    DELETE: (id: string) => `/quarantined_drops/${id}`,
  },
  /** Files the library has more than once (owners and admins). */
  DUPLICATES: {
    LIST: '/duplicates',
    MERGE: '/duplicates/merge',
  },
  /** The user's network drops that the library already had. */
  DUPLICATE_DROPS: '/duplicate_drops',
  SMART_FOLDERS: {
    LIST: '/smart_folders',
    CREATE: '/smart_folders',
    SHOW: (id: string | number) => `/smart_folders/${id}`,
    UPDATE: (id: string | number) => `/smart_folders/${id}`,
    DELETE: (id: string | number) => `/smart_folders/${id}`,
    ASSETS: (id: string | number) => `/smart_folders/${id}/assets`,
    PIN: (id: string | number) => `/smart_folders/${id}/pin`,
    UNPIN: (id: string | number) => `/smart_folders/${id}/unpin`,
    SIDEBAR: '/smart_folders/sidebar',
  },
  FACE_PEOPLE: {
    LIST: '/face_people',
    CREATE: '/face_people',
    SHOW: (id: string | number) => `/face_people/${id}`,
    UPDATE: (id: string | number) => `/face_people/${id}`,
    DELETE: (id: string | number) => `/face_people/${id}`,
  },
  FACE_DETECTIONS: {
    IDENTIFY: (id: string | number) => `/face_detections/${id}/identify`,
  },
  TAGS: {
    LIST: '/tags',
    CREATE: '/tags',
    SHOW: (id: string | number) => `/tags/${id}`,
    UPDATE: (id: string | number) => `/tags/${id}`,
    DELETE: (id: string | number) => `/tags/${id}`,
    POPULAR: '/tags/popular',
    SEARCH: '/tags/search',
  },
  GROUPS: {
    LIST: '/groups',
    CREATE: '/groups',
    SHOW: (id: string | number) => `/groups/${id}`,
    UPDATE: (id: string | number) => `/groups/${id}`,
    DELETE: (id: string | number) => `/groups/${id}`,
    ADD_MEMBER: (id: string | number) => `/groups/${id}/add_member`,
    REMOVE_MEMBER: (id: string | number) => `/groups/${id}/remove_member`,
  },
  DROP_ZONES: {
    LIST: '/drop_zones',
    CREATE: '/drop_zones',
    SHOW: (id: string | number) => `/drop_zones/${id}`,
    UPDATE: (id: string | number) => `/drop_zones/${id}`,
    DELETE: (id: string | number) => `/drop_zones/${id}`,
    SUBSCRIBE: (id: string | number) => `/drop_zones/${id}/subscribe`,
    UNSUBSCRIBE: (id: string | number) => `/drop_zones/${id}/unsubscribe`,
    FILES: (id: string | number) => `/drop_zones/${id}/files`,
  },
} as const

export interface AssetListFilters {
  search: string
  category: string
  tagIds?: number[]
}

/** Asset list URL for the current context (all assets, a drop zone or a smart folder). */
export const buildContextualAssetUrl = (
  context: { type: 'all' | 'drop_zone' | 'smart_folder'; id?: string },
  filters: AssetListFilters,
  pagination?: { page: number; per_page: number },
): string => {
  let baseUrl: string = API_ENDPOINTS.ASSETS.LIST
  if (context.type === 'drop_zone' && context.id) baseUrl = API_ENDPOINTS.DROP_ZONES.FILES(context.id)
  if (context.type === 'smart_folder' && context.id) baseUrl = API_ENDPOINTS.SMART_FOLDERS.ASSETS(context.id)

  const params = new URLSearchParams()
  if (filters.search.trim()) params.append('q', filters.search.trim())
  if (filters.category && filters.category !== 'all') params.append('category', filters.category)
  filters.tagIds?.forEach((id) => params.append('tag_ids[]', String(id)))
  if (pagination) {
    params.append('page', String(pagination.page))
    params.append('per_page', String(pagination.per_page))
  }
  return params.toString() ? `${baseUrl}?${params}` : baseUrl
}
