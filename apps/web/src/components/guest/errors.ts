import { GuestApiError } from '@/lib/guest/api'

const CODES = ['contact_needed', 'terms_changed', 'not_sent', 'too_many', 'wrong_code', 'already_confirmed', 'not_found', 'removed', 'signed_out', 'network'] as const

/** The message key under guest.errors for a failed request. */
export function errorKey(error: unknown): (typeof CODES)[number] | 'other' {
  const code = error instanceof GuestApiError ? error.code : ''
  return CODES.find((known) => known === code) ?? 'other'
}
