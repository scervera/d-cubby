'use client'

import Link from 'next/link'
import { Bars3Icon } from '@heroicons/react/24/outline'
import { useTranslations } from 'next-intl'

import { PublicBetaLabel } from '@/components/shared/PublicBeta'
import { BrandWordmark } from '@/components/ui/Brand'
import { ButtonLink, IconButton } from '@/components/ui/Button'
import LanguageMenu from '@/components/ui/LanguageMenu'
import ThemeToggle from '@/components/ui/ThemeToggle'
import { useAppConfig } from '@/hooks/useAppConfig'
import { useAuth } from '@/hooks/useAuth'

/** Fixed top bar (h-14). SharedLayout offsets its content and the sidebar below it. */
export default function AppHeader() {
  const t = useTranslations('nav')
  const { config } = useAppConfig()
  const { user } = useAuth()
  const org = config?.organization

  return (
    <header className="fixed inset-x-0 top-0 z-header h-14 border-b bg-surface">
      <div className="flex h-full items-center gap-2 px-2 sm:px-4">
        <IconButton
          id="hamburger-menu-button"
          className="lg:hidden"
          aria-label={t('toggleMenu')}
          onClick={() => window.dispatchEvent(new Event('toggleSidebar'))}
        >
          <Bars3Icon className="h-5 w-5" aria-hidden />
        </IconButton>

        <Link href="/assets" className="flex min-w-0 items-center gap-3 rounded-control px-1 py-1">
          <BrandWordmark height={26} />
          {org?.name && (
            <span className="hidden min-w-0 truncate border-l pl-3 text-xs text-subtle sm:inline">{org.name}</span>
          )}
        </Link>
        <PublicBetaLabel withNotice />

        <div className="ml-auto flex items-center gap-1">
          {user && (
            <div className="hidden sm:block">
              <ButtonLink href="/account" variant="ghost" className="max-w-[16rem]">
                <span className="truncate">{user.name}</span>
              </ButtonLink>
            </div>
          )}
          {/* No room on the narrowest phones; the language is on My account too. */}
          <div className="hidden min-[360px]:block">
            <LanguageMenu />
          </div>
          <ThemeToggle />
        </div>
      </div>
    </header>
  )
}
