'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { useTranslations } from 'next-intl'
import { UserCircleIcon } from '@heroicons/react/24/outline'

import { useAppConfig } from '@/hooks/useAppConfig'
import { eventsApi, type AssetSubmitter as Answer } from '@/lib/events/api'

import SubmitterContact from './SubmitterContact'

/**
 * In the asset details: that a guest sent this, and for owners and admins who. Nothing for
 * other assets, or when the answer doesn't come.
 */
export default function AssetSubmitter({ assetId }: { assetId: string | number }) {
  const t = useTranslations('events.submitter')
  const [answer, setAnswer] = useState<Answer | null>(null)
  const { config } = useAppConfig()
  const enabled = config?.features.events === true

  useEffect(() => {
    let cancelled = false
    setAnswer(null)
    if (!enabled) return
    eventsApi
      .submitter(assetId)
      .then((data) => !cancelled && setAnswer(data))
      .catch(() => {})
    return () => {
      cancelled = true
    }
  }, [assetId, enabled])

  if (!answer?.submitted_by_guest) return null
  const { submitter, event } = answer

  return (
    <section>
      <h4 className="flex items-center gap-1.5 text-sm font-semibold text-fg">
        <UserCircleIcon className="h-4 w-4 text-subtle" aria-hidden />
        {t('title')}
      </h4>
      {submitter && event && (
        <div className="mt-2 grid gap-3 rounded-card border bg-surface p-3 sm:grid-cols-2">
          <div className="min-w-0 space-y-1">
            <p className="text-sm font-medium break-words text-fg">{submitter.name}</p>
            <SubmitterContact submitter={submitter} />
          </div>
          <div className="min-w-0">
            <p className="text-xs text-subtle">{t('event')}</p>
            <p className="text-sm break-words text-fg">{event.name}</p>
            <Link href={`/events/${event.id}?status=approved&guest=${submitter.id}`} className="text-sm text-accent-text hover:underline">
              {t('showAll')}
            </Link>
          </div>
        </div>
      )}
    </section>
  )
}
