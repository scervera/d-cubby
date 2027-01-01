/**
 * The guest API (/api/v1/guest): what people without an account use to send files to an
 * event. Separate from lib/api.ts, which signs requests with the user's token.
 */
const BASE = '/api/v1/guest'

/** The invitation link as a QR code (PNG). Public, like the link. */
export const guestQrUrl = (token: string) => `${BASE}/events/${encodeURIComponent(token)}/qr`

export interface GuestEvent {
  name: string
  description: string | null
  organization: string
  status: 'open' | 'closed'
  closes_at: string
  terms: { version: number; body: string } | null
  channels: { sms: boolean; email: boolean }
  max_file_size: number
  max_files: number
}

export interface GuestSubmission {
  id: number
  client_id: string
  filename: string
  byte_size: number
  received_bytes: number
  status: 'uploading' | 'processing' | 'failed' | 'sent'
  error: string | null
}

export interface SignupInput {
  name: string
  email: string
  mobile: string
  terms_version: number
  accept_terms: boolean
  accept_texts: boolean
}

export interface PendingSignup {
  signup: string
  channel: 'sms' | 'email'
  sent_to: string
}

/** A refusal. `code` is the API's (or "network"); the page translates it. */
export class GuestApiError extends Error {
  constructor(
    readonly code: string,
    readonly status: number,
    readonly body: { details?: Record<string, string[]>; received_bytes?: number } = {},
  ) {
    super(code)
  }
}

async function request<T>(method: string, path: string, { token, json, body, signal }: { token?: string; json?: unknown; body?: Blob; signal?: AbortSignal } = {}): Promise<T> {
  const headers: Record<string, string> = {}
  if (token) headers.Authorization = `Bearer ${token}`
  if (json !== undefined) headers['Content-Type'] = 'application/json'
  if (body) headers['Content-Type'] = 'application/octet-stream'

  let response: Response
  try {
    response = await fetch(BASE + path, { method, headers, body: body ?? (json === undefined ? undefined : JSON.stringify(json)), signal, cache: 'no-store' })
  } catch {
    throw new GuestApiError('network', 0)
  }
  const data = await response.json().catch(() => null)
  if (!response.ok) throw new GuestApiError(data?.code ?? 'server', response.status, data ?? {})
  if (data === null) throw new GuestApiError('network', 0)
  return data as T
}

/** The page's language, so the code arrives in it. */
const pageLocale = () => (typeof document === 'undefined' ? '' : document.documentElement.lang)

export const guestApi = {
  event: (token: string) => request<{ event: GuestEvent }>('GET', `/events/${encodeURIComponent(token)}`).then((r) => r.event),
  signUp: (token: string, input: SignupInput) => request<PendingSignup>('POST', `/events/${encodeURIComponent(token)}/signups`, { json: { ...input, locale: pageLocale() } }),
  resendCode: (signup: string) => request<PendingSignup>('POST', `/signups/${signup}/code`, { json: { locale: pageLocale() } }),
  confirm: (signup: string, code: string) => request<{ token: string; name: string }>('POST', `/signups/${signup}/confirm`, { json: { code } }),
  submissions: (token: string) => request<{ submissions: GuestSubmission[] }>('GET', '/submissions', { token }).then((r) => r.submissions),
  submission: (token: string, id: number) => request<{ submission: GuestSubmission }>('GET', `/submissions/${id}`, { token }).then((r) => r.submission),
  announce: (token: string, file: { client_id: string; filename: string; byte_size: number }) =>
    request<{ submission: GuestSubmission }>('POST', '/submissions', { token, json: file }).then((r) => r.submission),
  sendChunk: (token: string, id: number, offset: number, body: Blob, signal?: AbortSignal) =>
    request<{ submission: GuestSubmission }>('PUT', `/submissions/${id}/chunk?offset=${offset}`, { token, body, signal }).then((r) => r.submission),
}
