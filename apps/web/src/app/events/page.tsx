'use client'

import { useCallback, useEffect, useState } from 'react'
import Link from 'next/link'
import { notFound, useRouter } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { CalendarDaysIcon, PlusIcon } from '@heroicons/react/24/outline'

import EventFormModal from '@/components/events/EventFormModal'
import { EventDates, EventStatusBadge } from '@/components/events/EventStatus'
import SharedLayout from '@/components/shared/SharedLayout'
import Badge from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import { EmptyState, PageHeader } from '@/components/ui/Panel'
import PageSpinner from '@/components/ui/PageSpinner'
import { LoadingBlock } from '@/components/ui/Spinner'
import { useAppConfig } from '@/hooks/useAppConfig'
import { useRequireAuth } from '@/hooks/useRequireAuth'
import { apiErrorMessage } from '@/lib/api'
import { canWrite, isAdmin } from '@/lib/auth/permissions'
import { eventsApi, type EventSummary } from '@/lib/events/api'
import { toast } from '@/lib/toast'

export default function EventsPage() {
  const { ready, user } = useRequireAuth()
  const { config } = useAppConfig()
  if (config && !config.features.events) notFound()
  const t = useTranslations('events')
  const router = useRouter()
  const [events, setEvents] = useState<EventSummary[] | null>(null)
  const [creating, setCreating] = useState(false)
  const admin = isAdmin(user)
  const allowed = ready && canWrite(user)

  const load = useCallback(async () => {
    try {
      setEvents(await eventsApi.list())
    } catch (error) {
      setEvents([])
      toast.error(apiErrorMessage(error, t('toasts.loadFailed')))
    }
  }, [t])

  useEffect(() => {
    if (allowed) void load()
    // Viewers have nothing to do here.
    else if (ready) router.replace('/assets')
  }, [allowed, ready, load, router])

  if (!allowed) return <PageSpinner />

  const createButton = (
    <Button onClick={() => setCreating(true)}>
      <PlusIcon className="h-4 w-4" aria-hidden />
      {t('create')}
    </Button>
  )

  return (
    <SharedLayout currentPage="events">
      <PageHeader title={t('title')} description={admin ? t('subtitle') : t('subtitleReview')} help="events" actions={admin && createButton} />

      {!events ? (
        <LoadingBlock />
      ) : events.length === 0 ? (
        <EmptyState icon={<CalendarDaysIcon aria-hidden />} title={t('emptyTitle')} description={admin ? t('emptyBody') : t('emptyBodyReview')} />
      ) : (
        <ul className="grid grid-cols-1 gap-3 md:grid-cols-2 xl:grid-cols-3">
          {events.map((event) => (
            <li key={event.id}>
              <Link href={`/events/${event.id}`} className="flex h-full flex-col rounded-card border bg-surface p-4 transition-colors duration-100 hover:border-accent-line hover:bg-hover">
                <div className="flex items-start justify-between gap-2">
                  <h2 className="min-w-0 truncate text-sm font-semibold text-fg">{event.name}</h2>
                  <EventStatusBadge status={event.status} />
                </div>
                {event.description && <p className="mt-1 line-clamp-2 text-sm text-muted">{event.description}</p>}
                <div className="mt-auto flex items-center justify-between gap-2 pt-4">
                  <span className="text-meta">
                    <EventDates event={event} />
                  </span>
                  {event.pending_count > 0 && <Badge tone="accent">{t('toReview', { count: event.pending_count })}</Badge>}
                </div>
              </Link>
            </li>
          ))}
        </ul>
      )}

      {creating && (
        <EventFormModal
          event={null}
          onClose={() => setCreating(false)}
          onSaved={(event) => {
            toast.success(t('toasts.created'))
            router.push(`/events/${event.id}`)
          }}
        />
      )}
    </SharedLayout>
  )
}
