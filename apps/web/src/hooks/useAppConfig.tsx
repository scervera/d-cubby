'use client'

import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from 'react'

import { api } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'

/** GET /api/v1/config. The optional fields are present only when signed in. */
export interface AppConfig {
  app_version: string
  setup_needed: boolean
  organization: { name: string; default_locale: string; logo_url: string | null } | null
  password_reset_by_email: boolean
  /** events: Events are turned on (EVENTS_ENABLED on the server). */
  features: { desktop_sync: boolean; events: boolean }
  /** LAN HTTPS: the public page that hands out the root certificate to trust. */
  ca_trust_url?: string | null
  max_file_size_gb?: number | null
  /** What the library takes. The Mac app reads it; the web app's own list is in lib/fileTypes.ts. */
  accepted_types?: { content_type: string; extensions: string[]; file_type: string; editable: boolean }[]
  ai_tagging_enabled?: boolean
  ai_provider?: string | null
  face_detection_enabled?: boolean
  smtp_enabled?: boolean
  /** "Download with watermark" is available (on, with a usable logo). */
  watermark_enabled?: boolean
  /** Public beta: false until the organization acknowledged the beta notice. */
  beta_acknowledged?: boolean
  /** Whether watched folders can take drops over WebDAV; reason says why not. */
  // max_file_mb: the largest file a drop takes when Cloudflare is in the way (100), else null.
  network_drops?: { available: boolean; reason: string | null; url?: string | null; max_file_mb?: number | null }
}

interface ConfigContextValue {
  config: AppConfig | null
  loading: boolean
  reload: () => Promise<AppConfig | null>
}

const ConfigContext = createContext<ConfigContextValue | undefined>(undefined)

export function AppConfigProvider({ children }: { children: ReactNode }) {
  const [config, setConfig] = useState<AppConfig | null>(null)
  const [loading, setLoading] = useState(true)

  const reload = useCallback(async () => {
    try {
      const { data } = await api.get<AppConfig>(API_ENDPOINTS.CONFIG)
      setConfig(data)
      return data
    } catch {
      return null
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    reload()
  }, [reload])

  return <ConfigContext.Provider value={{ config, loading, reload }}>{children}</ConfigContext.Provider>
}

export function useAppConfig() {
  const ctx = useContext(ConfigContext)
  if (!ctx) throw new Error('useAppConfig must be used within AppConfigProvider')
  return ctx
}
