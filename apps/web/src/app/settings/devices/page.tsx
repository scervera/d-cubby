'use client'

import { notFound } from 'next/navigation'
import { useEffect, useState } from 'react'
import { useTranslations } from 'next-intl'
import { ComputerDesktopIcon } from '@heroicons/react/24/outline'

import { FormError } from '@/components/forms/fields'
import SettingsPage, { Panel } from '@/components/settings/SettingsPage'
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import { Button } from '@/components/ui/Button'
import { EmptyState } from '@/components/ui/Panel'
import { LoadingBlock } from '@/components/ui/Spinner'
import { useAppConfig } from '@/hooks/useAppConfig'
import { api, apiErrorMessage } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'
import { toast } from '@/lib/toast'

interface Device {
  id: number
  name: string
  last_seen_at: string
  created_at: string
}

/** The signed-in user's own devices. They are paired in the Mac app, so there is no "add" here. */
function DevicesPageContent() {
  const t = useTranslations('settings.devices')
  const [devices, setDevices] = useState<Device[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [target, setTarget] = useState<Device | null>(null)
  const [revoking, setRevoking] = useState(false)

  useEffect(() => {
    api
      .get<{ devices: Device[] }>(API_ENDPOINTS.DEVICES.LIST)
      .then(({ data }) => setDevices(data.devices))
      .catch((err) => setError(apiErrorMessage(err, t('loadFailed'))))
  }, [t])

  const revoke = async () => {
    if (!target) return
    setRevoking(true)
    try {
      await api.delete(API_ENDPOINTS.DEVICES.REVOKE(target.id))
      setDevices((list) => list?.filter((d) => d.id !== target.id) ?? null)
      toast.success(t('revoked'))
    } catch (err) {
      toast.error(apiErrorMessage(err, t('revokeFailed')))
    } finally {
      setRevoking(false)
      setTarget(null)
    }
  }

  if (error) return <FormError message={error} />
  if (!devices) return <LoadingBlock label={t('loading')} />
  if (devices.length === 0) {
    return <EmptyState icon={<ComputerDesktopIcon />} title={t('empty')} description={t('emptyHint')} />
  }

  return (
    <>
      <Panel padded={false}>
        <ul className="divide-y divide-line">
          {devices.map((device) => (
            <li key={device.id} className="flex items-center justify-between gap-4 px-5 py-3">
              <div className="min-w-0">
                <div className="truncate text-sm font-medium text-fg">{device.name}</div>
                <div className="text-meta">
                  {t('lastUsed', { time: new Date(device.last_seen_at).toLocaleString() })} ·{' '}
                  {t('added', { date: new Date(device.created_at).toLocaleDateString() })}
                </div>
              </div>
              <Button variant="danger-ghost" size="sm" onClick={() => setTarget(device)}>
                {t('revoke')}
              </Button>
            </li>
          ))}
        </ul>
      </Panel>

      <ConfirmDialog
        open={!!target}
        title={t('revokeTitle')}
        body={target ? t('revokeConfirm', { name: target.name }) : ''}
        confirmLabel={t('revoke')}
        cancelLabel={t('cancel')}
        loading={revoking}
        onConfirm={revoke}
        onCancel={() => setTarget(null)}
      />
    </>
  )
}

export default function DevicesPage() {
  const t = useTranslations('settings.devices')
  const { config } = useAppConfig()
  if (config && !config.features.desktop_sync) notFound()

  return (
    <SettingsPage title={t('title')} description={t('description')} admin={false} currentPage="account" help="mac-app">
      <DevicesPageContent />
    </SettingsPage>
  )
}
