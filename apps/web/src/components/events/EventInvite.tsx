'use client'

import { useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'
import { ArrowDownTrayIcon, ArrowTopRightOnSquareIcon, EnvelopeIcon, LinkIcon } from '@heroicons/react/24/outline'

import { TextAreaField } from '@/components/forms/fields'
import CopyValue from '@/components/shared/CopyValue'
import { Button, buttonClass } from '@/components/ui/Button'
import { EmptyState, Panel } from '@/components/ui/Panel'
import { useAppConfig } from '@/hooks/useAppConfig'
import { apiErrorMessage } from '@/lib/api'
import { eventsApi, type EventDetail } from '@/lib/events/api'
import { invitationToken, parseEmails } from '@/lib/events/input'
import { guestQrUrl } from '@/lib/guest/api'
import { toast } from '@/lib/toast'

const MAX_EMAILS = 100

/** The invitation: link, QR code and emails. Owners and admins only, while the event is open. */
export default function EventInvite({ event }: { event: EventDetail }) {
  const t = useTranslations('events.invite')
  const { config } = useAppConfig()

  if (event.status !== 'open' || !event.url) {
    return <EmptyState icon={<LinkIcon aria-hidden />} title={t('notOpenTitle')} description={event.status === 'closed' ? t('notOpenClosed') : t('notOpenDraft')} />
  }

  const qr = guestQrUrl(invitationToken(event.url))
  return (
    <div className="grid items-start gap-4 lg:grid-cols-2">
      <div className="space-y-4">
        <Panel title={t('linkTitle')} description={t('linkBody')}>
          <div className="space-y-3">
            <CopyValue value={event.url} label={t('linkLabel')} />
            <a href={event.url} target="_blank" rel="noreferrer" className={buttonClass({ variant: 'ghost', size: 'sm' })}>
              <ArrowTopRightOnSquareIcon className="h-4 w-4" aria-hidden />
              {t('openLink')}
            </a>
          </div>
        </Panel>
        <Panel title={t('emailTitle')} description={t('emailBody')}>
          {config?.smtp_enabled ? <EmailForm eventId={event.id} /> : <p className="text-sm text-muted">{t('noEmail')}</p>}
        </Panel>
      </div>
      <Panel title={t('qrTitle')} description={t('qrBody')}>
        <div className="flex flex-col items-center gap-4">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={qr} alt={t('qrAlt')} className="aspect-square w-full max-w-64 rounded-card" />
          <a href={qr} download={`${event.name} QR.png`} className={buttonClass()}>
            <ArrowDownTrayIcon className="h-4 w-4" aria-hidden />
            {t('qrDownload')}
          </a>
        </div>
      </Panel>
    </div>
  )
}

function EmailForm({ eventId }: { eventId: number }) {
  const t = useTranslations('events.invite')
  const [text, setText] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [sending, setSending] = useState(false)
  const { valid, invalid } = parseEmails(text)

  const onSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (invalid.length > 0) return setError(t('emailInvalid', { list: invalid.slice(0, 5).join(', ') }))
    if (valid.length > MAX_EMAILS) return setError(t('emailTooMany', { count: valid.length, max: MAX_EMAILS }))
    setError(null)
    setSending(true)
    try {
      toast.success(t('sent', { count: await eventsApi.invite(eventId, valid) }))
      setText('')
    } catch (err) {
      setError(apiErrorMessage(err, t('sendFailed')))
    } finally {
      setSending(false)
    }
  }

  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <TextAreaField
        id="invite-emails"
        label={t('emailLabel')}
        hint={t('emailHint', { max: MAX_EMAILS })}
        error={error}
        value={text}
        onChange={(e) => {
          setText(e.target.value)
          setError(null)
        }}
        rows={4}
        autoComplete="off"
        spellCheck={false}
      />
      <Button type="submit" variant="secondary" loading={sending} disabled={!text.trim()}>
        <EnvelopeIcon className="h-4 w-4" aria-hidden />
        {t('send', { count: valid.length })}
      </Button>
    </form>
  )
}
