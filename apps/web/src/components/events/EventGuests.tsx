'use client'

import { useCallback, useEffect, useState } from 'react'
import { useLocale, useTranslations } from 'next-intl'
import { UsersIcon } from '@heroicons/react/24/outline'

import ConfirmDialog from '@/components/shared/ConfirmDialog'
import Badge from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import { EmptyState } from '@/components/ui/Panel'
import { LoadingBlock } from '@/components/ui/Spinner'
import { TABLE } from '@/components/ui/table'
import { apiErrorMessage } from '@/lib/api'
import { eventsApi, REVIEW_STATUSES, type EventGuest, type ReviewStatus } from '@/lib/events/api'
import { formatDateTime } from '@/lib/format'
import { toast } from '@/lib/toast'

import SubmitterContact from './SubmitterContact'

/** Files that arrived whole. */
const total = (guest: EventGuest) => REVIEW_STATUSES.reduce((sum, status) => sum + (guest.counts[status] ?? 0), 0)

/** The submitter records. Owners and admins only. */
export default function EventGuests({ eventId, guestsCount, onShowFiles }: { eventId: number; guestsCount?: number; onShowFiles: (guestId: number, status: ReviewStatus) => void }) {
  const t = useTranslations('events')
  const tCommon = useTranslations('common')
  const locale = useLocale()
  const [guests, setGuests] = useState<EventGuest[] | null>(null)
  const [removing, setRemoving] = useState<EventGuest | null>(null)
  const [saving, setSaving] = useState(false)

  const load = useCallback(async () => {
    try {
      setGuests(await eventsApi.guests(eventId))
    } catch (error) {
      setGuests((current) => current ?? [])
      toast.error(apiErrorMessage(error, t('toasts.guestsFailed')))
    }
  }, [eventId, t])

  // Again when someone signs up (the page refreshes the count).
  useEffect(() => {
    void load()
  }, [load, guestsCount])

  const setRemoved = async (guest: EventGuest, removed: boolean) => {
    setSaving(true)
    try {
      await eventsApi.setGuestRemoved(eventId, guest.id, removed)
      setRemoving(null)
      await load()
    } catch (error) {
      toast.error(apiErrorMessage(error, t('toasts.guestFailed')))
    } finally {
      setSaving(false)
    }
  }

  if (!guests) return <LoadingBlock />
  if (guests.length === 0) return <EmptyState icon={<UsersIcon aria-hidden />} title={t('guests.emptyTitle')} description={t('guests.emptyBody')} />

  return (
    <div className="space-y-3">
      <p className="text-sm text-muted">{t('guests.privacy')}</p>
      <div className={TABLE.wrap} tabIndex={0} role="region" aria-label={t('tabs.guests')}>
        <table className={TABLE.table}>
          <thead className={TABLE.head}>
            <tr>
              <th className={TABLE.th}>{t('guests.name')}</th>
              <th className={TABLE.th}>{t('guests.contact')}</th>
              <th className={TABLE.th}>{t('guests.signedUp')}</th>
              <th className={TABLE.th}>{t('guests.files')}</th>
              <th className={TABLE.th}>
                <span className="sr-only">{t('guests.actions')}</span>
              </th>
            </tr>
          </thead>
          <tbody className={TABLE.body}>
            {guests.map((guest) => (
              <tr key={guest.id} className={TABLE.row}>
                <td className={TABLE.td}>
                  <span className="flex flex-wrap items-center gap-2 font-medium">
                    {guest.name}
                    {guest.removed_at && <Badge tone="danger">{t('guests.removed')}</Badge>}
                  </span>
                </td>
                <td className={TABLE.td}>
                  <SubmitterContact submitter={guest} />
                </td>
                <td className={TABLE.tdMeta}>{formatDateTime(guest.created_at, locale)}</td>
                <td className={TABLE.tdMeta}>
                  {total(guest) > 0 ? (
                    <button type="button" onClick={() => onShowFiles(guest.id, REVIEW_STATUSES.find((status) => guest.counts[status])!)} aria-label={t('guests.showFiles', { count: total(guest), name: guest.name })} className="text-accent-text hover:underline">
                      {total(guest)}
                    </button>
                  ) : (
                    0
                  )}
                </td>
                <td className={`${TABLE.td} text-right`}>
                  {guest.removed_at ? (
                    <Button variant="ghost" size="sm" disabled={saving} onClick={() => setRemoved(guest, false)}>
                      {t('guests.allow')}
                    </Button>
                  ) : (
                    <Button variant="danger-ghost" size="sm" onClick={() => setRemoving(guest)}>
                      {t('guests.remove')}
                    </Button>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <ConfirmDialog
        open={!!removing}
        title={t('guests.confirmTitle', { name: removing?.name ?? '' })}
        body={t('guests.confirmBody')}
        cancelLabel={tCommon('cancel')}
        confirmLabel={t('guests.remove')}
        loading={saving}
        onCancel={() => setRemoving(null)}
        onConfirm={() => removing && setRemoved(removing, true)}
      />
    </div>
  )
}
