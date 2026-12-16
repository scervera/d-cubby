'use client'

import { useCallback, useEffect, useState } from 'react'
import { useFormatter, useTranslations } from 'next-intl'

import { FormError } from '@/components/forms/fields'
import { Button } from '@/components/ui/Button'
import { LoadingBlock } from '@/components/ui/Spinner'
import { guestApi, GuestApiError, type GuestEvent, type PendingSignup } from '@/lib/guest/api'
import { readSession, writeSession, type GuestSession } from '@/lib/guest/session'

import GuestCode from './GuestCode'
import GuestShell from './GuestShell'
import GuestSignup from './GuestSignup'
import GuestUpload from './GuestUpload'

/** Accept the invitation, confirm a code, then send files. */
export default function GuestEventPage({ token }: { token: string }) {
  const t = useTranslations('guest')
  const format = useFormatter()
  const [event, setEvent] = useState<GuestEvent | null>(null)
  const [problem, setProblem] = useState<'not_found' | 'load_failed' | null>(null)
  const [session, setSession] = useState<GuestSession>({})
  const [notice, setNotice] = useState<string | null>(null)

  const load = useCallback(async () => {
    setProblem(null)
    try {
      setEvent(await guestApi.event(token))
    } catch (error) {
      setProblem(error instanceof GuestApiError && error.status === 404 ? 'not_found' : 'load_failed')
    }
  }, [token])

  useEffect(() => {
    setSession(readSession(token))
    void load()
  }, [token, load])

  const remember = useCallback(
    (next: GuestSession) => {
      setSession(next)
      writeSession(token, next)
    },
    [token],
  )

  // Closed while the page was open, or an administrator removed the guest.
  const onSignedOut = useCallback(() => {
    remember({})
    setNotice('signed_out')
    void load()
  }, [load, remember])

  const startOver = useCallback(
    (reason: string | null = null) => {
      remember({})
      setNotice(reason)
    },
    [remember],
  )

  if (problem === 'not_found') {
    return (
      <GuestShell heading={t('notFoundTitle')}>
        <p className="text-center text-sm text-muted">{t('notFound')}</p>
      </GuestShell>
    )
  }
  if (problem) {
    return (
      <GuestShell>
        <FormError message={t('loadFailed')} />
        <Button onClick={load} className="min-h-12 w-full">{t('tryAgain')}</Button>
      </GuestShell>
    )
  }
  if (!event) {
    return (
      <GuestShell>
        <LoadingBlock />
      </GuestShell>
    )
  }
  if (event.status !== 'open') {
    return (
      <GuestShell heading={t('closedTitle')} intro={<p className="text-sm text-muted">{event.name}</p>}>
        <p className="text-center text-sm text-muted">{t('closed')}</p>
      </GuestShell>
    )
  }

  return (
    <GuestShell heading={event.name} intro={<p className="text-sm text-muted">{t('invitedBy', { organization: event.organization })}</p>}>
      <div className="space-y-2 text-center">
        {event.description && <p className="text-sm break-words whitespace-pre-line text-fg">{event.description}</p>}
        <p className="text-meta">{t('openUntil', { date: format.dateTime(new Date(event.closes_at), { dateStyle: 'medium', timeStyle: 'short' }) })}</p>
      </div>
      <div className="rounded-dialog border bg-surface p-5">
        {session.token ? (
          <GuestUpload event={event} token={session.token} name={session.name ?? ''} onSignedOut={onSignedOut} />
        ) : session.pending ? (
          <GuestCode
            pending={session.pending}
            onConfirmed={({ token: guestToken, name }) => {
              setNotice(null)
              remember({ token: guestToken, name })
            }}
            onStartOver={startOver}
            onClosed={load}
          />
        ) : (
          <GuestSignup
            event={event}
            eventToken={token}
            notice={notice}
            onPending={(pending: PendingSignup) => {
              setNotice(null)
              remember({ pending })
            }}
            onReload={load}
          />
        )}
      </div>
    </GuestShell>
  )
}
