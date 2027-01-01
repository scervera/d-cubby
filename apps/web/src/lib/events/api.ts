import { api } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'

export type EventStatus = 'draft' | 'open' | 'closed'
export type ReviewStatus = 'pending' | 'approved' | 'rejected'
export const REVIEW_STATUSES: ReviewStatus[] = ['pending', 'approved', 'rejected']
export type ReviewAction = 'approve' | 'reject' | 'restore'
/** What keeps an event from being published. */
export type EventProblem = 'terms' | 'closing_date' | 'no_codes' | 'not_public'

export interface EventSummary {
  id: number
  name: string
  description: string | null
  status: EventStatus
  closes_at: string
  published_at: string | null
  closed_at: string | null
  created_at: string
  pending_count: number
}

/** Submissions by status; statuses without any are left out. */
export type SubmissionCounts = Partial<Record<ReviewStatus | 'uploading' | 'processing' | 'failed', number>>

/** The optional fields are for owners and admins. */
export interface EventDetail extends EventSummary {
  counts: SubmissionCounts
  max_file_size_mb?: number
  max_files_per_guest?: number
  url?: string
  terms?: string | null
  guests_count?: number
  problems?: { code: EventProblem; message: string }[]
}

export interface EventInput {
  name: string
  description: string
  closes_at: string
  terms: string
  max_file_size_mb: number
  max_files_per_guest: number
}

/** The submitter record, for owners and admins only. */
export interface Submitter {
  id: number
  name: string
  email: string | null
  mobile: string | null
  email_confirmed: boolean
  mobile_confirmed: boolean
  /** Erased some days after the event closed (EVENT_CONTACT_RETENTION_DAYS). */
  contact_erased: boolean
  removed_at: string | null
  created_at: string
}

export interface EventGuest extends Submitter {
  counts: SubmissionCounts
}

export interface Submission {
  id: number
  event_id: number
  filename: string
  byte_size: number
  content_type: string
  status: ReviewStatus
  asset_id: number | null
  asset_deleted: boolean
  created_at: string
  reviewed_at: string | null
  reviewed_by: string | null
  /** When a rejected file is removed. */
  purge_after: string | null
  /** These addresses stop working after an hour. */
  preview_url: string | null
  file_url: string | null
  /** Owners and admins only. */
  submitter?: Submitter
}

export interface SubmissionPage {
  submissions: Submission[]
  page: number
  per_page: number
  total: number
}

export interface AssetSubmitter {
  submitted_by_guest: boolean
  submitter?: Submitter
  event?: { id: number; name: string }
}

const E = API_ENDPOINTS.EVENTS
type EventResponse = { event: EventDetail }
type SubmissionResponse = { submission: Submission }

export const eventsApi = {
  list: async () => (await api.get<{ events: EventSummary[] }>(E.LIST)).data.events,
  get: async (id: number | string) => (await api.get<EventResponse>(E.SHOW(id))).data.event,
  create: async (event: EventInput) => (await api.post<EventResponse>(E.LIST, { event })).data.event,
  update: async (id: number, event: Partial<EventInput>) => (await api.patch<EventResponse>(E.SHOW(id), { event })).data.event,
  delete: async (id: number) => {
    await api.delete(E.SHOW(id))
  },
  /** Also reopens a closed event. */
  publish: async (id: number) => (await api.post<EventResponse>(E.PUBLISH(id))).data.event,
  close: async (id: number) => (await api.post<EventResponse>(E.CLOSE(id))).data.event,
  /** Emails each address the link; returns how many. */
  invite: async (id: number, emails: string[]) => (await api.post<{ sent: number }>(E.INVITATIONS(id), { emails })).data.sent,

  guests: async (id: number) => (await api.get<{ guests: EventGuest[] }>(E.GUESTS(id))).data.guests,
  setGuestRemoved: async (id: number, guestId: number, removed: boolean) => {
    await api.patch(E.GUEST(id, guestId), { removed })
  },

  submissions: async (id: number, params: { status: ReviewStatus; page: number; guest_id?: number }) =>
    (await api.get<SubmissionPage>(E.SUBMISSIONS(id), { params })).data,
  submission: async (id: number) => (await api.get<SubmissionResponse>(E.SUBMISSION(id))).data.submission,
  review: async (id: number, action: ReviewAction) => (await api.post<SubmissionResponse>(E.REVIEW(id, action))).data.submission,
  submitter: async (assetId: number | string) => (await api.get<AssetSubmitter>(E.SUBMITTER(assetId))).data,
}
