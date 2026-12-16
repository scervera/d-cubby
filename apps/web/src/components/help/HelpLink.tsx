'use client'

import Link from 'next/link'
import { useTranslations } from 'next-intl'
import { QuestionMarkCircleIcon } from '@heroicons/react/24/outline'

import { helpHref, type HelpTopic } from '@/lib/help/topics'

/** A small link to the Help article about what's on screen. */
export default function HelpLink({ topic, className = '' }: { topic: HelpTopic; className?: string }) {
  const t = useTranslations('help')
  return (
    <Link
      href={helpHref(topic)}
      className={`inline-flex items-center gap-1 text-sm text-accent-text underline-offset-3 hover:underline ${className}`}
    >
      <QuestionMarkCircleIcon className="h-4 w-4 shrink-0" aria-hidden />
      <span>{t('link')}</span>
    </Link>
  )
}
