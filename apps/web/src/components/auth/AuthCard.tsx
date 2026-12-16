'use client'

import type { ReactNode } from 'react'

import { PublicBetaLabel } from '@/components/shared/PublicBeta'
import { BrandWordmark } from '@/components/ui/Brand'
import ThemeToggle from '@/components/ui/ThemeToggle'
import { useAppConfig } from '@/hooks/useAppConfig'

/** Centered panel for signed-out pages (sign-in, password reset, setup). */
export default function AuthCard({ title, subtitle, children, wide }: { title: string; subtitle?: ReactNode; children: ReactNode; wide?: boolean }) {
  const { config } = useAppConfig()
  const org = config?.organization
  return (
    <div className="flex min-h-screen flex-col items-center justify-center px-4 py-10">
      <div className="fixed top-3 right-3">
        <ThemeToggle />
      </div>
      <div className={`w-full ${wide ? 'max-w-2xl' : 'max-w-sm'}`}>
        <div className="mb-6 flex flex-col items-center gap-4 text-center">
          <BrandWordmark height={48} />
          <PublicBetaLabel withNotice />
          {org?.name && <p className="max-w-full truncate text-xs text-subtle">{org.name}</p>}
        </div>
        <div className="rounded-dialog border bg-surface p-6 sm:p-7">
          <h1 className="text-xl font-semibold tracking-tight text-fg">{title}</h1>
          {subtitle && <div className="mt-1.5 text-sm text-muted">{subtitle}</div>}
          <div className="mt-6">{children}</div>
        </div>
      </div>
    </div>
  )
}
