'use client'

import Link from 'next/link'
import type { ReactNode } from 'react'
import { useTranslations } from 'next-intl'

import HelpLink from '@/components/help/HelpLink'
import CopyValue from '@/components/shared/CopyValue'
import { useAppConfig } from '@/hooks/useAppConfig'

const richText = {
  b: (chunks: ReactNode) => <strong className="font-medium">{chunks}</strong>,
  link: (chunks: ReactNode) => (
    <Link href="/settings/app-passwords" className="text-accent-text underline underline-offset-3">
      {chunks}
    </Link>
  ),
}

/** How to connect to a folder's WebDAV address from a Mac, a Windows PC or Cyberduck. */
export default function DropConnectPanel({ url }: { url: string }) {
  const t = useTranslations('watchedFolders.connect')
  const { config } = useAppConfig()
  const trustUrl = config?.ca_trust_url
  const maxFileMb = config?.network_drops?.max_file_mb

  return (
    <details className="mt-3 rounded-control border bg-sunken p-3 text-sm text-fg">
      <summary className="cursor-pointer font-medium">{t('title')}</summary>
      <div className="mt-3 space-y-3">
        <CopyValue value={url} label={t('address')} />
        <p className="text-muted">{t.rich('signIn', richText)}</p>
        {maxFileMb && <p className="text-muted">{t('sizeLimit', { mb: maxFileMb })}</p>}
        {trustUrl && (
          <p className="text-muted">
            {t.rich('trust', {
              trust: (chunks: ReactNode) => (
                <a href={trustUrl} target="_blank" rel="noreferrer" className="text-accent-text underline underline-offset-3">
                  {chunks}
                </a>
              ),
            })}
          </p>
        )}
        <dl className="space-y-2">
          <div>
            <dt className="font-medium">{t('macTitle')}</dt>
            <dd className="text-muted">{t.rich('mac', richText)}</dd>
          </div>
          <div>
            <dt className="font-medium">{t('windowsTitle')}</dt>
            <dd className="text-muted">{t.rich('windows', richText)}</dd>
          </div>
          <div>
            <dt className="font-medium">{t('cyberduckTitle')}</dt>
            <dd className="text-muted">{t.rich('cyberduck', richText)}</dd>
          </div>
        </dl>
        <p className="text-xs text-subtle">{t('privacy')}</p>
        <HelpLink topic="network-drops" />
      </div>
    </details>
  )
}
