'use client'

import { useCallback, useEffect, useState } from 'react'
import Link from 'next/link'
import { notFound, useParams, useRouter, useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { ChevronLeftIcon, EllipsisHorizontalIcon, LockClosedIcon, PencilIcon, TrashIcon } from '@heroicons/react/24/outline'

import EventFormModal from '@/components/events/EventFormModal'
import EventGuests from '@/components/events/EventGuests'
import EventInvite from '@/components/events/EventInvite'
import EventReview from '@/components/events/EventReview'
import { EventDates, EventStatusBadge } from '@/components/events/EventStatus'
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import SharedLayout from '@/components/shared/SharedLayout'
import { Button, buttonClass } from '@/components/ui/Button'
import { Menu, MenuItem } from '@/components/ui/Menu'
import { PageHeader, Panel } from '@/components/ui/Panel'
import PageSpinner from '@/components/ui/PageSpinner'
import SegmentedControl from '@/components/ui/SegmentedControl'
import { LoadingBlock } from '@/components/ui/Spinner'
import { useAppConfig } from '@/hooks/useAppConfig'
import { useRequireAuth } from '@/hooks/useRequireAuth'
import { apiErrorMessage } from '@/lib/api'
import { canWrite, isAdmin } from '@/lib/auth/permissions'
import { eventsApi, REVIEW_STATUSES, type EventDetail, type ReviewStatus } from '@/lib/events/api'
import { toast } from '@/lib/toast'

type Tab = 'review' | 'guests' | 'invite'
const REFRESH_MS = 30_000

export default function EventPage() {
  const { ready, user } = useRequireAuth()
  const { config } = useAppConfig()
  if (config && !config.features.events) notFound()
  const { id } = useParams<{ id: string }>()
  const params = useSearchParams()
  const router = useRouter()
  const t = useTranslations('events')
  const tCommon = useTranslations('common')
  const admin = isAdmin(user)
  const allowed = ready && canWrite(user)

  const [event, setEvent] = useState<EventDetail | null>(null)
  const [editing, setEditing] = useState(false)
  const [confirming, setConfirming] = useState<'close' | 'delete' | null>(null)
  const [busy, setBusy] = useState(false)
  const [showProblems, setShowProblems] = useState(false)

  // In the address, so a view can be linked to (from an asset's submitter) and survives a reload.
  const askedTab = params.get('tab')
  const tab: Tab = admin && (askedTab === 'guests' || askedTab === 'invite') ? askedTab : 'review'
  const status = REVIEW_STATUSES.find((value) => value === params.get('status')) ?? 'pending'
  const guestId = admin ? Number(params.get('guest')) || null : null

  const show = (next: { tab?: Tab; status?: ReviewStatus; guest?: number | null }) => {
    const query = new URLSearchParams()
    if (next.tab && next.tab !== 'review') query.set('tab', next.tab)
    if (next.status && next.status !== 'pending') query.set('status', next.status)
    if (next.guest) query.set('guest', String(next.guest))
    router.replace(`/events/${id}${query.size ? `?${query}` : ''}`, { scroll: false })
  }

  const load = useCallback(async () => {
    try {
      setEvent(await eventsApi.get(id))
    } catch (error) {
      toast.error(apiErrorMessage(error, t('toasts.loadOneFailed')))
      router.replace('/events')
    }
  }, [id, router, t])

  useEffect(() => {
    if (allowed) void load()
    else if (ready) router.replace('/assets')
  }, [allowed, ready, load, router])

  // Guests keep sending while the page is open.
  const isOpen = event?.status === 'open'
  useEffect(() => {
    if (!allowed || !isOpen) return
    const timer = setInterval(() => {
      if (document.visibilityState === 'visible') eventsApi.get(id).then(setEvent, () => {})
    }, REFRESH_MS)
    return () => clearInterval(timer)
  }, [allowed, isOpen, id])

  if (!allowed) return <PageSpinner />

  const act = async (action: () => Promise<void>, failed: string) => {
    setBusy(true)
    try {
      await action()
      setConfirming(null)
    } catch (error) {
      toast.error(apiErrorMessage(error, failed))
    } finally {
      setBusy(false)
    }
  }

  const publish = (target: EventDetail) => {
    if (target.problems?.length) return setShowProblems(true)
    void act(async () => {
      setEvent(await eventsApi.publish(target.id))
      setShowProblems(false)
      toast.success(t('toasts.published'))
      show({ tab: 'invite' })
    }, t('toasts.publishFailed'))
  }

  const close = (target: EventDetail) =>
    act(async () => {
      setEvent(await eventsApi.close(target.id))
      toast.success(t('toasts.closed'))
    }, t('toasts.closeFailed'))

  const remove = (target: EventDetail) =>
    act(async () => {
      await eventsApi.delete(target.id)
      toast.success(t('toasts.deleted'))
      router.replace('/events')
    }, t('toasts.deleteFailed'))

  const problems = event?.problems ?? []

  return (
    <SharedLayout currentPage="events">
      <Link href="/events" className={buttonClass({ variant: 'ghost', size: 'sm', className: '-ml-2.5 self-start' })}>
        <ChevronLeftIcon className="h-4 w-4" aria-hidden />
        {t('back')}
      </Link>

      {!event ? (
        <LoadingBlock />
      ) : (
        <>
          <PageHeader
            title={event.name}
            description={event.description}
            actions={
              admin && (
                <>
                  <Button variant="secondary" onClick={() => setEditing(true)}>
                    <PencilIcon className="h-4 w-4" aria-hidden />
                    {t('actions.edit')}
                  </Button>
                  {event.status !== 'open' && (
                    <Button variant={event.status === 'draft' ? 'primary' : 'secondary'} onClick={() => publish(event)} loading={busy && !confirming}>
                      {t(event.status === 'draft' ? 'actions.publish' : 'actions.reopen')}
                    </Button>
                  )}
                  <Menu label={t('actions.more')} button={<EllipsisHorizontalIcon className="h-5 w-5" aria-hidden />} buttonClassName={buttonClass({ icon: true })}>
                    {event.status === 'open' && (
                      <MenuItem icon={<LockClosedIcon aria-hidden />} onClick={() => setConfirming('close')}>
                        {t('actions.close')}
                      </MenuItem>
                    )}
                    <MenuItem danger icon={<TrashIcon aria-hidden />} onClick={() => setConfirming('delete')}>
                      {t('actions.delete')}
                    </MenuItem>
                  </Menu>
                </>
              )
            }
          >
            <div className="mt-2 flex flex-wrap items-center gap-2">
              <EventStatusBadge status={event.status} />
              <span className="text-meta">
                <EventDates event={event} />
              </span>
            </div>
          </PageHeader>

          {admin && (event.status === 'draft' || (event.status === 'closed' && showProblems && problems.length > 0)) && (
            <Panel title={problems.length > 0 ? t('publishPanel.notReady') : t('publishPanel.ready')}>
              {problems.length > 0 ? (
                <ul className="list-disc space-y-1 pl-5 text-sm text-fg">
                  {problems.map((problem) => (
                    <li key={problem.code}>{t(`problems.${problem.code}`)}</li>
                  ))}
                </ul>
              ) : (
                <p className="text-sm text-muted">{t('publishPanel.readyBody')}</p>
              )}
            </Panel>
          )}

          {admin && event.status !== 'draft' && (
            <SegmentedControl<Tab>
              label={t('tabs.label')}
              value={tab}
              onChange={(next) => show({ tab: next })}
              segments={[
                { value: 'review', label: t('tabs.review') },
                {
                  value: 'guests',
                  label: (
                    <>
                      {t('tabs.guests')} <span className="tabular-nums text-subtle">{event.guests_count}</span>
                    </>
                  ),
                },
                { value: 'invite', label: t('tabs.invite') },
              ]}
            />
          )}

          {event.status !== 'draft' && tab === 'review' && (
            <EventReview event={event} admin={admin} status={status} guestId={guestId} onFilter={(nextStatus, guest) => show({ status: nextStatus, guest })} onChanged={load} />
          )}
          {event.status !== 'draft' && tab === 'guests' && (
            <EventGuests eventId={event.id} guestsCount={event.guests_count} onShowFiles={(guest, nextStatus) => show({ status: nextStatus, guest })} />
          )}
          {event.status !== 'draft' && tab === 'invite' && <EventInvite event={event} />}

          {editing && (
            <EventFormModal
              event={event}
              onClose={() => setEditing(false)}
              onSaved={(saved) => {
                setEvent(saved)
                setEditing(false)
                toast.success(t('toasts.updated'))
              }}
            />
          )}
          <ConfirmDialog
            open={confirming !== null}
            title={t(confirming === 'delete' ? 'confirmDelete.title' : 'confirmClose.title')}
            body={confirming === 'delete' ? t('confirmDelete.body', { name: event.name }) : t('confirmClose.body')}
            cancelLabel={tCommon('cancel')}
            confirmLabel={t(confirming === 'delete' ? 'actions.delete' : 'actions.close')}
            loading={busy}
            onCancel={() => setConfirming(null)}
            onConfirm={() => (confirming === 'delete' ? remove(event) : close(event))}
          />
        </>
      )}
    </SharedLayout>
  )
}
