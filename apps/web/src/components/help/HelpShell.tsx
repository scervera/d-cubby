'use client'

import type { ReactNode } from 'react'

import SharedLayout from '@/components/shared/SharedLayout'
import PageSpinner from '@/components/ui/PageSpinner'
import { PageHeader } from '@/components/ui/Panel'
import { useRequireAuth } from '@/hooks/useRequireAuth'

/** The signed-in frame of the Help pages: sidebar, header and title. */
export default function HelpShell({
  title,
  description,
  before,
  children,
}: {
  title: string
  description?: ReactNode
  /** Above the title, such as a link back to all topics. */
  before?: ReactNode
  children: ReactNode
}) {
  const { ready } = useRequireAuth()
  if (!ready) return <PageSpinner />
  return (
    <SharedLayout currentPage="help" showAssetCategories={false}>
      <div className="mx-auto w-full max-w-3xl space-y-6">
        {before}
        <PageHeader title={title} description={description} />
        {children}
      </div>
    </SharedLayout>
  )
}
