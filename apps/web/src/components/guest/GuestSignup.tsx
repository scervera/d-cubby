'use client'

import { useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'

import { CheckField, FormError, TextField } from '@/components/forms/fields'
import { Button } from '@/components/ui/Button'
import { guestApi, GuestApiError, type GuestEvent, type PendingSignup } from '@/lib/guest/api'

import { errorKey } from './errors'

const FIELDS = ['name', 'email', 'mobile', 'terms_accepted_at', 'texts_accepted_at'] as const
type Field = (typeof FIELDS)[number]

/** Accepting the invitation: name, a way to send a code, and the terms. */
export default function GuestSignup({
  event,
  eventToken,
  notice,
  onPending,
  onReload,
}: {
  event: GuestEvent
  eventToken: string
  /** A key under guest.errors to show first, such as why the guest is back here. */
  notice: string | null
  onPending: (pending: PendingSignup) => void
  onReload: () => Promise<void>
}) {
  const t = useTranslations('guest')
  const [name, setName] = useState('')
  const [mobile, setMobile] = useState('')
  const [email, setEmail] = useState('')
  const [acceptTerms, setAcceptTerms] = useState(false)
  const [acceptTexts, setAcceptTexts] = useState(false)
  const [error, setError] = useState<string | null>(notice)
  const [invalid, setInvalid] = useState<Field[]>([])
  const [sending, setSending] = useState(false)

  const { sms, email: byEmail } = event.channels
  // A code goes to the mobile number if there is one, so that needs consent to texts.
  const byText = sms && mobile.trim() !== ''
  const fieldError = (field: Field) => (invalid.includes(field) ? t(`fields.${field}`) : null)

  const onSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    setInvalid([])

    const missing: Field[] = []
    if (!name.trim()) missing.push('name')
    if (!acceptTerms) missing.push('terms_accepted_at')
    if (byText && !acceptTexts) missing.push('texts_accepted_at')
    if (missing.length > 0) return setInvalid(missing)
    if (!byText && !(byEmail && email.trim())) return setError('contact_needed')

    setSending(true)
    try {
      onPending(
        await guestApi.signUp(eventToken, {
          name,
          email,
          mobile,
          terms_version: event.terms?.version ?? 0,
          accept_terms: acceptTerms,
          accept_texts: byText && acceptTexts,
        }),
      )
    } catch (err) {
      setSending(false)
      const code = err instanceof GuestApiError ? err.code : ''
      const details = err instanceof GuestApiError ? Object.keys(err.body.details ?? {}) : []
      const fields = FIELDS.filter((field) => details.includes(field))
      if (fields.length > 0) return setInvalid(fields)
      if (code === 'terms_changed') setAcceptTerms(false)
      setError(errorKey(err))
      if (code === 'terms_changed' || code === 'closed') await onReload()
    }
  }

  return (
    // noValidate: the browser's own messages would be in its language, not the page's.
    <form onSubmit={onSubmit} noValidate className="space-y-4">
      <h2 className="text-lg font-semibold text-fg">{t('signup.title')}</h2>
      <FormError message={error && t(`errors.${error}` as 'errors.other')} />
      <TextField label={t('signup.name')} name="name" autoComplete="name" maxLength={120} required value={name} onChange={(e) => setName(e.target.value)} error={fieldError('name')} />
      <p id="guest-contact" className="text-sm text-muted">{t(sms && byEmail ? 'signup.contactEither' : byEmail ? 'signup.contactEmail' : 'signup.contactMobile')}</p>
      <TextField label={t('signup.mobile')} name="mobile" type="tel" inputMode="tel" autoComplete="tel" placeholder={t('signup.mobilePlaceholder')} required={!byEmail} value={mobile} onChange={(e) => setMobile(e.target.value)} error={fieldError('mobile')} />
      <TextField label={t('signup.email')} name="email" type="email" inputMode="email" autoComplete="email" required={!sms} value={email} onChange={(e) => setEmail(e.target.value)} error={fieldError('email')} />
      <p className="text-xs text-subtle">{t('signup.privacy')}</p>

      <div className="space-y-1.5">
        <h3 id="guest-terms" className="text-sm font-semibold text-fg">{t('signup.terms')}</h3>
        <div tabIndex={0} role="region" aria-labelledby="guest-terms" className="max-h-48 overflow-y-auto rounded-control border bg-sunken p-3 text-sm break-words whitespace-pre-line text-fg">
          {event.terms?.body}
        </div>
      </div>
      <div className="space-y-3">
        <Consent checked={acceptTerms} onChange={setAcceptTerms} label={t('signup.acceptTerms')} error={fieldError('terms_accepted_at')} />
        {byText && <Consent checked={acceptTexts} onChange={setAcceptTexts} label={t('signup.acceptTexts')} hint={t('signup.acceptTextsHint')} error={fieldError('texts_accepted_at')} />}
      </div>
      <Button type="submit" loading={sending} className="min-h-12 w-full">{t('signup.submit')}</Button>
    </form>
  )
}

function Consent({ checked, onChange, label, hint, error }: { checked: boolean; onChange: (checked: boolean) => void; label: string; hint?: string; error: string | null }) {
  return (
    <div>
      <CheckField checked={checked} onChange={(e) => onChange(e.target.checked)} label={label} hint={hint} aria-invalid={error ? true : undefined} />
      {error && <p role="alert" className="mt-1 text-xs text-danger-text">{error}</p>}
    </div>
  )
}
