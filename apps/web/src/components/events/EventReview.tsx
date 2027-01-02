'use client'

import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useLocale, useTranslations } from 'next-intl'
import { CheckCircleIcon, PhotoIcon } from '@heroicons/react/24/outline'
import { PlayIcon } from '@heroicons/react/20/solid'

import { CheckField, inputClass } from '@/components/forms/fields'
import Pagination from '@/components/shared/Pagination'
import { Button } from '@/components/ui/Button'
import { EmptyState } from '@/components/ui/Panel'
import SegmentedControl from '@/components/ui/SegmentedControl'
import { LoadingBlock } from '@/components/ui/Spinner'
import { apiErrorMessage } from '@/lib/api'
import { eventsApi, REVIEW_STATUSES, type EventDetail, type EventGuest, type ReviewAction, type ReviewStatus, type Submission, type SubmissionPage } from '@/lib/events/api'
import { formatBytes, formatDateTime } from '@/lib/format'
import { toast } from '@/lib/toast'

import LibraryAsset from '@/components/shared/LibraryAsset'
import SubmissionViewer from './SubmissionViewer'

const DONE = { approve: 'approved', reject: 'rejected', restore: 'restored' } as const

/** What guests sent, by decision. Owners and admins also see, and filter by, who sent it. */
export default function EventReview({
  event,
  admin,
  status,
  guestId,
  onFilter,
  onChanged,
}: {
  event: EventDetail
  admin: boolean
  status: ReviewStatus
  guestId: number | null
  onFilter: (status: ReviewStatus, guestId: number | null) => void
  /** Something was reviewed: refresh the event's counts. */
  onChanged: () => Promise<void>
}) {
  const t = useTranslations('events')
  const [page, setPage] = useState(1)
  const [result, setResult] = useState<SubmissionPage | null>(null)
  const [guests, setGuests] = useState<EventGuest[]>([])
  const [selected, setSelected] = useState<Set<number>>(new Set())
  const [openId, setOpenId] = useState<number | null>(null)
  const [openAssetId, setOpenAssetId] = useState<number | null>(null)
  const [busy, setBusy] = useState(false)
  const latest = useRef(0)

  const load = useCallback(async () => {
    const request = ++latest.current
    try {
      const next = await eventsApi.submissions(event.id, { status, page, guest_id: guestId ?? undefined })
      if (request !== latest.current) return
      // The last page emptied while it was reviewed.
      if (next.submissions.length === 0 && page > 1) return setPage(Math.max(1, Math.ceil(next.total / next.per_page)))
      setResult(next)
    } catch (error) {
      if (request !== latest.current) return
      setResult((current) => current ?? { submissions: [], page: 1, per_page: 50, total: 0 })
      toast.error(apiErrorMessage(error, t('toasts.loadOneFailed')))
    }
  }, [event.id, status, page, guestId, t])

  // Also when the count changes: the page asks for it again while the event is open.
  const count = event.counts[status] ?? 0
  useEffect(() => {
    void load()
  }, [load, count])

  useEffect(() => {
    setPage(1)
    setResult(null)
    setSelected(new Set())
    setOpenId(null)
    setOpenAssetId(null)
  }, [status, guestId])

  useEffect(() => {
    if (admin) eventsApi.guests(event.id).then(setGuests, () => {})
  }, [admin, event])

  const shownCounts = guestId ? guests.find((guest) => guest.id === guestId)?.counts : event.counts
  const items = useMemo(() => result?.submissions ?? [], [result])
  const chosen = items.filter((item) => selected.has(item.id))
  const openIndex = items.findIndex((item) => item.id === openId)
  const open = openIndex >= 0 ? items[openIndex] : null

  const review = async (targets: Submission[], action: ReviewAction, openNext: number | null = null) => {
    setBusy(true)
    let done = 0
    let failure: unknown = null
    // One at a time: each approval copies the file's record into the library.
    for (const target of targets) {
      try {
        await eventsApi.review(target.id, action)
        done++
      } catch (error) {
        failure = error
      }
    }
    if (done > 0) toast.success(t(`toasts.${DONE[action]}`, { count: done }))
    if (failure) toast.error(targets.length === 1 ? apiErrorMessage(failure, t('toasts.reviewFailed')) : t('toasts.reviewSomeFailed', { count: targets.length - done }))
    setSelected(new Set())
    // Before the list reloads without the reviewed ones, so the viewer stays open.
    setOpenId(openNext)
    await Promise.all([load(), onChanged()])
    setBusy(false)
  }

  // From the viewer: on to the next one, so a batch can be reviewed without closing it.
  const reviewOpen = (action: ReviewAction) => {
    if (!open) return
    const next = items[openIndex + 1] ?? items[openIndex - 1]
    void review([open], action, next?.id ?? null)
  }

  const toggle = (id: number) =>
    setSelected((current) => {
      const next = new Set(current)
      if (!next.delete(id)) next.add(id)
      return next
    })

  const arriving = (event.counts.uploading ?? 0) + (event.counts.processing ?? 0)

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <SegmentedControl
          label={t('review.statusLabel')}
          value={status}
          onChange={(next) => onFilter(next, guestId)}
          segments={REVIEW_STATUSES.map((value) => ({
            value,
            label: (
              <>
                {t(`review.${value}`)} <span className="tabular-nums text-subtle">{shownCounts?.[value] ?? 0}</span>
              </>
            ),
          }))}
        />
        {admin && guests.length > 0 && (
          <label className="flex items-center gap-2 text-sm whitespace-nowrap text-muted">
            {t('review.guestFilter')}
            <select value={guestId ?? ''} onChange={(e) => onFilter(status, e.target.value ? Number(e.target.value) : null)} className={`${inputClass} w-auto max-w-56`}>
              <option value="">{t('review.everyone')}</option>
              {guests.map((guest) => (
                <option key={guest.id} value={guest.id}>
                  {guest.name}
                </option>
              ))}
            </select>
          </label>
        )}
      </div>

      {status === 'pending' && arriving > 0 && <p className="text-sm text-muted">{t('review.receiving', { count: arriving })}</p>}

      {items.length > 0 && status !== 'approved' && (
        <div className="flex min-h-9 flex-wrap items-center justify-between gap-3">
          <CheckField
            label={t('review.selectAll')}
            checked={chosen.length === items.length}
            onChange={(e) => setSelected(e.target.checked ? new Set(items.map((item) => item.id)) : new Set())}
            disabled={busy}
          />
          {chosen.length > 0 && (
            <div className="flex flex-wrap gap-2">
              {status === 'pending' ? (
                <>
                  <Button variant="danger-ghost" onClick={() => review(chosen, 'reject')} disabled={busy}>
                    {t('review.rejectCount', { count: chosen.length })}
                  </Button>
                  <Button onClick={() => review(chosen, 'approve')} loading={busy}>
                    {t('review.approveCount', { count: chosen.length })}
                  </Button>
                </>
              ) : (
                <Button variant="secondary" onClick={() => review(chosen, 'restore')} loading={busy}>
                  {t('review.restore')}
                </Button>
              )}
            </div>
          )}
        </div>
      )}

      {!result ? (
        <LoadingBlock />
      ) : items.length === 0 ? (
        <EmptyState icon={status === 'pending' ? <CheckCircleIcon aria-hidden /> : <PhotoIcon aria-hidden />} title={t(`review.empty.${status}`)} description={t(`review.empty.${status}Body`)} />
      ) : (
        <ul className="grid grid-cols-2 gap-4 sm:grid-cols-3 lg:grid-cols-4 xl:grid-cols-5">
          {items.map((item) => (
            <SubmissionCard
              key={item.id}
              item={item}
              selected={selected.has(item.id)}
              onToggle={status === 'approved' ? undefined : () => toggle(item.id)}
              onOpen={status !== 'approved' ? () => setOpenId(item.id) : item.asset_id && !item.asset_deleted ? () => setOpenAssetId(item.asset_id) : undefined}
            />
          ))}
        </ul>
      )}

      {result && result.total > result.per_page && (
        <Pagination
          currentPage={page}
          totalPages={Math.ceil(result.total / result.per_page)}
          totalItems={result.total}
          itemsPerPage={result.per_page}
          onPageChange={(next) => {
            setSelected(new Set())
            setPage(next)
          }}
        />
      )}

      {open && (
        <SubmissionViewer
          key={open.id}
          submission={open}
          admin={admin}
          busy={busy}
          onReview={reviewOpen}
          onPrevious={openIndex > 0 && !busy ? () => setOpenId(items[openIndex - 1].id) : undefined}
          onNext={openIndex < items.length - 1 && !busy ? () => setOpenId(items[openIndex + 1].id) : undefined}
          onClose={() => setOpenId(null)}
        />
      )}
      {openAssetId && (
        <LibraryAsset
          key={openAssetId}
          assetId={openAssetId}
          onClose={() => {
            setOpenAssetId(null)
            // It may have been deleted or given another poster frame.
            void load()
          }}
        />
      )}
    </div>
  )
}

function SubmissionCard({ item, selected, onToggle, onOpen }: { item: Submission; selected: boolean; onToggle?: () => void; onOpen?: () => void }) {
  const t = useTranslations('events.review')
  const locale = useLocale()
  const [failed, setFailed] = useState<string | null>(null)
  const picture = item.preview_url && item.preview_url !== failed ? item.preview_url : null

  return (
    <li className="min-w-0">
      <div className={`relative aspect-square overflow-hidden rounded-tile bg-sunken ${selected ? 'outline-2 outline-offset-2 outline-accent' : ''}`}>
        <button type="button" onClick={onOpen} disabled={!onOpen} aria-label={t('open', { name: item.filename })} className="flex h-full w-full items-center justify-center">
          {picture ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={picture} alt="" loading="lazy" onError={() => setFailed(picture)} className="h-full w-full object-cover" />
          ) : (
            <PhotoIcon className="h-8 w-8 text-subtle" aria-hidden />
          )}
        </button>
        {item.content_type.startsWith('video/') && (
          <span className="pointer-events-none absolute bottom-1.5 left-1.5 flex h-6 w-6 items-center justify-center rounded-control bg-scrim text-on-scrim">
            <PlayIcon className="h-3.5 w-3.5" aria-hidden />
          </span>
        )}
        {onToggle && (
          <label className="absolute top-0 left-0 flex h-10 w-10 cursor-pointer items-center justify-center">
            <span className="flex h-7 w-7 items-center justify-center rounded-control bg-scrim">
              <input type="checkbox" checked={selected} onChange={onToggle} aria-label={t('select', { name: item.filename })} className="h-4 w-4" />
            </span>
          </label>
        )}
      </div>
      <p className="mt-2 truncate text-sm font-medium text-fg" title={item.submitter?.name ?? item.filename}>
        {item.submitter?.name ?? item.filename}
      </p>
      <p className="text-meta truncate">
        {formatBytes(item.byte_size)} · {formatDateTime(item.created_at, locale)}
      </p>
      {item.asset_deleted && <p className="text-xs text-warning-text">{t('inRecycleBin')}</p>}
    </li>
  )
}
