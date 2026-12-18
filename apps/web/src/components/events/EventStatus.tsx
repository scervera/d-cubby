'use client'

import { useLocale, useTranslations } from 'next-intl'

import Badge, { type BadgeTone } from '@/components/ui/Badge'
import type { EventStatus, EventSummary } from '@/lib/events/api'
import { formatDateTime } from '@/lib/format'

const TONES: Record<EventStatus, BadgeTone> = { draft: 'neutral', open: 'success', closed: 'warning' }

export function EventStatusBadge({ status }: { status: EventStatus }) {
  const t = useTranslations('events')
  return <Badge tone={TONES[status]}>{t(`status.${status}`)}</Badge>
}

/** "Open until …" or "Closed …", in the viewer's time zone. */
export function EventDates({ event }: { event: EventSummary }) {
  const t = useTranslations('events')
  const locale = useLocale()
  if (event.status !== 'closed') return <>{t('closesOn', { date: formatDateTime(event.closes_at, locale) })}</>
  return <>{t('closedOn', { date: formatDateTime(event.closed_at ?? event.closes_at, locale) })}</>
}
