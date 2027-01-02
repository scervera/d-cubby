'use client'

import { useTranslations } from 'next-intl'

import DuplicatesSettings from '@/components/settings/DuplicatesSettings'
import SettingsPage from '@/components/settings/SettingsPage'

export default function DuplicatesSettingsPage() {
  const t = useTranslations('settings.duplicates')
  return (
    <SettingsPage title={t('title')} description={t('description')} help="duplicates">
      <DuplicatesSettings />
    </SettingsPage>
  )
}
