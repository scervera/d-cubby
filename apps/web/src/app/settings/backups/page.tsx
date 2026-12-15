'use client'

import { useTranslations } from 'next-intl'

import BackupsSettings from '@/components/settings/BackupsSettings'
import SettingsPage from '@/components/settings/SettingsPage'

export default function BackupsSettingsPage() {
  const t = useTranslations('settings.backups')
  return (
    <SettingsPage title={t('title')} description={t('description')} help="backups">
      <BackupsSettings />
    </SettingsPage>
  )
}
