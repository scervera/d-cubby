'use client'

import { useState, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { ExclamationTriangleIcon } from '@heroicons/react/24/outline'

import Badge from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import { useAppConfig } from '@/hooks/useAppConfig'
import { useAuth } from '@/hooks/useAuth'
import { api, apiErrorMessage } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'
import { betaBannerState } from '@/lib/publicBeta'

/** The public beta notice: its title and text, in a warning callout. */
export function PublicBetaNotice({ children }: { children?: ReactNode }) {
  const t = useTranslations('common.beta')
  return (
    <div role="note" aria-label={t('regionLabel')} className="flex gap-2 rounded-card bg-warning-subtle p-3 text-sm text-fg">
      <ExclamationTriangleIcon className="h-5 w-5 shrink-0 text-warning-text" aria-hidden />
      <div className="min-w-0 space-y-2">
        <p className="font-medium">{t('title')}</p>
        <p>{t('message')}</p>
        {children}
      </div>
    </div>
  )
}

/** The "Public Beta" label. With withNotice, it opens the full notice. */
export function PublicBetaLabel({ withNotice = false }: { withNotice?: boolean }) {
  const t = useTranslations('common.beta')
  const [open, setOpen] = useState(false)
  const label = <Badge tone="warning" className="shrink-0 whitespace-nowrap">{t('label')}</Badge>
  if (!withNotice) return label
  return (
    <>
      <button type="button" className="shrink-0 cursor-pointer rounded-full hover:opacity-80" title={t('showNotice')} aria-label={`${t('label')}: ${t('showNotice')}`} onClick={() => setOpen(true)}>
        {label}
      </button>
      {open && (
        <Modal title={t('title')} onClose={() => setOpen(false)} size="sm">
          <p className="text-sm text-fg">{t('message')}</p>
        </Modal>
      )}
    </>
  )
}

/**
 * For workspaces set up before setup asked for the acknowledgment: the notice, at the top of
 * every signed-in page, until an owner or admin acknowledges it. It never blocks anything.
 */
export function PublicBetaBanner() {
  const t = useTranslations('common.beta')
  const { config, reload } = useAppConfig()
  const { user } = useAuth()
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const state = betaBannerState(config, user)
  if (state === 'none') return null

  const acknowledge = async () => {
    setSaving(true)
    setError(null)
    try {
      await api.patch(API_ENDPOINTS.ORGANIZATION, { organization: { acknowledge_beta: true } })
      await reload()
    } catch (err) {
      setError(apiErrorMessage(err, t('acknowledgeFailed')))
    } finally {
      setSaving(false)
    }
  }

  return (
    <PublicBetaNotice>
      {state === 'acknowledge' ? (
        <div className="flex flex-wrap items-center gap-3">
          <Button variant="secondary" size="sm" onClick={acknowledge} loading={saving}>{t('acknowledgeButton')}</Button>
          <span className="text-xs text-muted">{t('acknowledge')}</span>
          {error && <span role="alert" className="text-xs text-danger-text">{error}</span>}
        </div>
      ) : (
        <p className="text-xs text-muted">{t('adminWillAcknowledge')}</p>
      )}
    </PublicBetaNotice>
  )
}
