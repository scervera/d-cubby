'use client'

import { useEffect, useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'
import { KeyIcon } from '@heroicons/react/24/outline'

import { FormError, TextField } from '@/components/forms/fields'
import SettingsPage, { Panel } from '@/components/settings/SettingsPage'
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import CopyValue from '@/components/shared/CopyValue'
import { Button } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import { EmptyState } from '@/components/ui/Panel'
import { LoadingBlock } from '@/components/ui/Spinner'
import { useAuth } from '@/hooks/useAuth'
import { api, apiErrorMessage } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'
import { toast } from '@/lib/toast'

interface AppPassword {
  id: number
  name: string
  created_at: string
  last_used_at: string | null
}

/**
 * The signed-in user's app passwords: what Finder, Windows Explorer and Cyberduck use to
 * connect to drop folders over WebDAV, instead of the account password.
 */
function AppPasswordsContent() {
  const t = useTranslations('settings.appPasswords')
  const tCommon = useTranslations('common')
  const { user } = useAuth()
  const [passwords, setPasswords] = useState<AppPassword[] | null>(null)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [name, setName] = useState('')
  const [creating, setCreating] = useState(false)
  const [createError, setCreateError] = useState<string | null>(null)
  // The new password, shown once.
  const [created, setCreated] = useState<{ name: string; password: string } | null>(null)
  const [target, setTarget] = useState<AppPassword | null>(null)
  const [revoking, setRevoking] = useState(false)

  useEffect(() => {
    api
      .get<AppPassword[]>(API_ENDPOINTS.APP_PASSWORDS.LIST)
      .then(({ data }) => setPasswords(data))
      .catch((err) => setLoadError(apiErrorMessage(err, t('loadFailed'))))
  }, [t])

  const create = async (e: FormEvent) => {
    e.preventDefault()
    setCreateError(null)
    setCreating(true)
    try {
      const { data } = await api.post<AppPassword & { password: string }>(API_ENDPOINTS.APP_PASSWORDS.CREATE, { name: name.trim() })
      const { password, ...rest } = data
      setPasswords((list) => [rest, ...(list ?? [])])
      setCreated({ name: rest.name, password })
      setName('')
    } catch (err) {
      setCreateError(apiErrorMessage(err, t('createFailed')))
    } finally {
      setCreating(false)
    }
  }

  const revoke = async () => {
    if (!target) return
    setRevoking(true)
    try {
      await api.delete(API_ENDPOINTS.APP_PASSWORDS.REVOKE(target.id))
      setPasswords((list) => list?.filter((p) => p.id !== target.id) ?? null)
      toast.success(t('revoked'))
    } catch (err) {
      toast.error(apiErrorMessage(err, t('revokeFailed')))
    } finally {
      setRevoking(false)
      setTarget(null)
    }
  }

  return (
    <div className="space-y-6">
      <Panel title={t('createTitle')} description={t('createDescription')}>
        <form onSubmit={create} className="flex max-w-xl flex-col gap-3 sm:flex-row sm:items-end">
          <TextField
            className="flex-1"
            label={t('nameLabel')}
            name="app_password_name"
            placeholder={t('namePlaceholder')}
            maxLength={120}
            required
            value={name}
            onChange={(e) => setName(e.target.value)}
          />
          <Button type="submit" loading={creating}>
            {t('create')}
          </Button>
        </form>
        <div className="mt-3">
          <FormError message={createError} />
        </div>
      </Panel>

      {loadError ? (
        <FormError message={loadError} />
      ) : !passwords ? (
        <LoadingBlock label={t('loading')} />
      ) : passwords.length === 0 ? (
        <EmptyState icon={<KeyIcon />} title={t('empty')} description={t('emptyHint')} />
      ) : (
        <Panel padded={false}>
          <ul className="divide-y divide-line">
            {passwords.map((p) => (
              <li key={p.id} className="flex items-center justify-between gap-4 px-5 py-3">
                <div className="min-w-0">
                  <div className="truncate text-sm font-medium text-fg">{p.name}</div>
                  <div className="text-meta">
                    {p.last_used_at ? t('lastUsed', { time: new Date(p.last_used_at).toLocaleString() }) : t('neverUsed')} ·{' '}
                    {t('added', { date: new Date(p.created_at).toLocaleDateString() })}
                  </div>
                </div>
                <Button variant="danger-ghost" size="sm" onClick={() => setTarget(p)}>
                  {t('revoke')}
                </Button>
              </li>
            ))}
          </ul>
        </Panel>
      )}

      {created && (
        <Modal
          title={t('createdTitle', { name: created.name })}
          onClose={() => setCreated(null)}
          dismissable={false}
          footer={<Button onClick={() => setCreated(null)}>{t('done')}</Button>}
        >
          <div className="space-y-4 text-sm text-fg">
            <p>{t('createdBody')}</p>
            <CopyValue value={created.password} label={t('passwordLabel')} />
            {user && <p className="text-muted">{t('createdUsername', { email: user.email })}</p>}
            <p className="text-muted">{t('createdOnce')}</p>
          </div>
        </Modal>
      )}

      <ConfirmDialog
        open={!!target}
        title={t('revokeTitle')}
        body={target ? t('revokeConfirm', { name: target.name }) : ''}
        confirmLabel={t('revoke')}
        cancelLabel={tCommon('cancel')}
        loading={revoking}
        onConfirm={revoke}
        onCancel={() => setTarget(null)}
      />
    </div>
  )
}

export default function AppPasswordsPage() {
  const t = useTranslations('settings.appPasswords')
  return (
    <SettingsPage title={t('title')} description={t('description')} admin={false} currentPage="account" help="app-passwords">
      <AppPasswordsContent />
    </SettingsPage>
  )
}
