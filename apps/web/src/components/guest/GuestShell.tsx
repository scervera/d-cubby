'use client'

import type { ReactNode } from 'react'
import { useTranslations } from 'next-intl'

import { PublicBetaLabel } from '@/components/shared/PublicBeta'
import { BrandMark } from '@/components/ui/Brand'
import ThemeToggle from '@/components/ui/ThemeToggle'

/** The frame of the guest page. The event comes first; D-cubby is a footnote. */
export default function GuestShell({ heading, intro, children }: { heading?: string; intro?: ReactNode; children: ReactNode }) {
  const t = useTranslations('guest')
  return (
    // Inputs of 16px or more: iPhones zoom the page into smaller ones.
    <div className="mx-auto flex min-h-dvh w-full max-w-md flex-col px-4 py-6 [&_input:not([type=checkbox])]:text-base">
      <div className="flex justify-end">
        <ThemeToggle />
      </div>
      <main className="flex-1 space-y-6 pb-10">
        {heading && (
          <header className="space-y-1.5 text-center">
            {intro}
            <h1 className="text-2xl font-semibold tracking-tight break-words text-fg">{heading}</h1>
          </header>
        )}
        {children}
      </main>
      <footer className="flex items-center justify-center gap-2 text-xs text-subtle">
        <BrandMark className="h-5" />
        {t('poweredBy')}
        <PublicBetaLabel />
      </footer>
    </div>
  )
}
