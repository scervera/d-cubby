'use client'

import { useTranslations } from 'next-intl'

import Badge from '@/components/ui/Badge'
import type { Submitter } from '@/lib/events/api'

/** A guest's email and mobile number, and which of them was confirmed. Owners and admins only. */
export default function SubmitterContact({ submitter }: { submitter: Submitter }) {
  const t = useTranslations('events.contact')
  const row = (kind: 'email' | 'mobile', value: string | null, confirmed: boolean) =>
    value && (
      <li className="flex flex-wrap items-center gap-x-2 gap-y-1">
        <a href={`${kind === 'email' ? 'mailto' : 'tel'}:${value}`} aria-label={`${t(kind)}: ${value}`} className="text-sm break-all text-accent-text hover:underline">
          {value}
        </a>
        <Badge tone={confirmed ? 'success' : 'neutral'}>{confirmed ? t('confirmed') : t('unconfirmed')}</Badge>
      </li>
    )

  if (submitter.contact_erased) return <p className="text-meta">{t('erased')}</p>

  return (
    <ul className="space-y-1">
      {row('email', submitter.email, submitter.email_confirmed)}
      {row('mobile', submitter.mobile, submitter.mobile_confirmed)}
    </ul>
  )
}
