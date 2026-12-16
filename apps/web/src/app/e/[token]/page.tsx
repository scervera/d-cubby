import type { Metadata } from 'next'
import { getTranslations } from 'next-intl/server'

import GuestEventPage from '@/components/guest/GuestEventPage'
import type { GuestEvent } from '@/lib/guest/api'

type Props = { params: Promise<{ token: string }> }

async function fetchEvent(token: string): Promise<GuestEvent | null> {
  const api = process.env.API_INTERNAL_URL
  if (!api) return null
  try {
    const res = await fetch(`${api}/api/v1/guest/events/${encodeURIComponent(token)}`, { cache: 'no-store' })
    return res.ok ? (await res.json()).event : null
  } catch {
    return null
  }
}

/** The event's name, for the preview that messaging apps show with the link. */
export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const event = await fetchEvent((await params).token)
  const t = await getTranslations('guest')
  // The address is the invitation: keep it out of search engines and other sites' logs.
  const base: Metadata = { robots: { index: false, follow: false }, referrer: 'no-referrer' }
  if (!event) return base

  const title = t('metaTitle', { event: event.name })
  const description = t('metaDescription', { organization: event.organization })
  return { ...base, title, description, openGraph: { title, description } }
}

/** An event's invitation link: people without an account sign up and send photos and videos. */
export default async function Page({ params }: Props) {
  return <GuestEventPage token={(await params).token} />
}
