'use client'

import { useEffect, useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'

import { FormError, TextField } from '@/components/forms/fields'
import { Button } from '@/components/ui/Button'
import { guestApi, GuestApiError, type PendingSignup } from '@/lib/guest/api'

import { errorKey } from './errors'

const RESEND_AFTER = 30

/** Entering the code that was texted or emailed. */
export default function GuestCode({
  pending,
  onConfirmed,
  onStartOver,
  onClosed,
}: {
  pending: PendingSignup
  onConfirmed: (result: { token: string; name: string }) => void
  onStartOver: (reason?: string | null) => void
  onClosed: () => Promise<void>
}) {
  const t = useTranslations('guest')
  const [code, setCode] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [resent, setResent] = useState(false)
  const [busy, setBusy] = useState<'confirm' | 'resend' | null>(null)
  const [wait, setWait] = useState(RESEND_AFTER)

  useEffect(() => {
    if (wait <= 0) return
    const timer = setTimeout(() => setWait(wait - 1), 1000)
    return () => clearTimeout(timer)
  }, [wait])

  const failed = async (err: unknown) => {
    setBusy(null)
    const code = err instanceof GuestApiError ? err.code : ''
    if (code === 'closed') return onClosed()
    if (code === 'not_found' || code === 'already_confirmed' || code === 'removed') return onStartOver(code)
    setError(errorKey(err))
  }

  const confirm = async (value: string) => {
    if (busy) return
    setError(null)
    setResent(false)
    setBusy('confirm')
    try {
      onConfirmed(await guestApi.confirm(pending.signup, value))
    } catch (err) {
      await failed(err)
    }
  }

  const resend = async () => {
    setError(null)
    setResent(false)
    setBusy('resend')
    try {
      await guestApi.resendCode(pending.signup)
      setCode('')
      setResent(true)
      setWait(RESEND_AFTER)
      setBusy(null)
    } catch (err) {
      await failed(err)
    }
  }

  const onSubmit = (e: FormEvent) => {
    e.preventDefault()
    if (code.length === 6) void confirm(code)
    else setError('wrong_code')
  }

  return (
    <form onSubmit={onSubmit} noValidate className="space-y-4">
      <h2 className="text-lg font-semibold text-fg">{t('code.title')}</h2>
      <p className="text-sm break-words text-muted">{t(pending.channel === 'sms' ? 'code.sentSms' : 'code.sentEmail', { contact: pending.sent_to })}</p>
      <FormError message={error && t(`errors.${error}` as 'errors.other')} />
      {resent && <p role="status" className="text-sm text-success-text">{t('code.resent')}</p>}
      {/* one-time-code: phones offer the code from the text message. */}
      <TextField
        label={t('code.label')}
        name="code"
        inputMode="numeric"
        autoComplete="one-time-code"
        autoFocus
        className="[&_input]:text-center [&_input]:tabular-nums [&_input]:tracking-widest"
        value={code}
        onChange={(e) => {
          const digits = e.target.value.replace(/\D/g, '').slice(0, 6)
          setCode(digits)
          // Filled in by the phone, or the last digit typed.
          if (digits.length === 6 && digits !== code) void confirm(digits)
        }}
      />
      <Button type="submit" loading={busy === 'confirm'} className="min-h-12 w-full">{t('code.submit')}</Button>
      <div className="flex flex-wrap justify-between gap-2">
        <Button variant="ghost" onClick={resend} loading={busy === 'resend'} disabled={wait > 0}>
          {wait > 0 ? t('code.resendIn', { seconds: wait }) : t('code.resend')}
        </Button>
        <Button variant="ghost" onClick={() => onStartOver()}>{t('code.change')}</Button>
      </div>
    </form>
  )
}
