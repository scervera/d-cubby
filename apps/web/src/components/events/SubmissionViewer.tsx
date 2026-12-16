'use client'

import { useEffect, useState } from 'react'
import { useLocale, useTranslations } from 'next-intl'
import { ArrowDownTrayIcon, CheckIcon, ChevronLeftIcon, ChevronRightIcon } from '@heroicons/react/24/outline'

import { Button, IconButton } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import { useDownloadSettings } from '@/hooks/useDownloadSettings'
import { eventsApi, type ReviewAction, type Submission } from '@/lib/events/api'
import { formatBytes, formatDateTime } from '@/lib/format'

import SubmitterContact from './SubmitterContact'

/** One submission, large, with what is known about it and the decision. */
export default function SubmissionViewer({
  submission: listed,
  admin,
  busy,
  onReview,
  onPrevious,
  onNext,
  onClose,
}: {
  submission: Submission
  admin: boolean
  busy: boolean
  onReview: (action: ReviewAction) => void
  onPrevious?: () => void
  onNext?: () => void
  onClose: () => void
}) {
  const t = useTranslations('events.review')
  const locale = useLocale()
  const { downloadFile } = useDownloadSettings()
  const [submission, setSubmission] = useState(listed)
  const [videoFailed, setVideoFailed] = useState(false)
  const isVideo = submission.content_type.startsWith('video/')

  // The addresses in the list may have expired.
  useEffect(() => {
    let cancelled = false
    eventsApi
      .submission(listed.id)
      .then((fresh) => !cancelled && setSubmission(fresh))
      .catch(() => {})
    return () => {
      cancelled = true
    }
  }, [listed.id])

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      // A focused video uses the arrow keys to seek.
      if (e.metaKey || e.ctrlKey || e.altKey || e.target instanceof HTMLVideoElement) return
      if (e.key === 'ArrowLeft') onPrevious?.()
      if (e.key === 'ArrowRight') onNext?.()
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  }, [onPrevious, onNext])

  const label = 'text-xs text-subtle'
  const value = 'text-sm break-words text-fg'

  return (
    <Modal
      title={submission.filename}
      onClose={onClose}
      size="xl"
      bodyClassName="overflow-y-auto md:flex"
      headerActions={
        <>
          <IconButton aria-label={t('viewer.previous')} onClick={onPrevious} disabled={!onPrevious}>
            <ChevronLeftIcon className="h-5 w-5" aria-hidden />
          </IconButton>
          <IconButton aria-label={t('viewer.next')} onClick={onNext} disabled={!onNext}>
            <ChevronRightIcon className="h-5 w-5" aria-hidden />
          </IconButton>
        </>
      }
      footer={
        listed.status === 'pending' ? (
          <>
            <Button variant="danger-ghost" onClick={() => onReview('reject')} disabled={busy}>
              {t('reject')}
            </Button>
            <Button onClick={() => onReview('approve')} loading={busy}>
              <CheckIcon className="h-4 w-4" aria-hidden />
              {t('approve')}
            </Button>
          </>
        ) : (
          <Button variant="secondary" onClick={() => onReview('restore')} loading={busy}>
            {t('restore')}
          </Button>
        )
      }
    >
      <div className="flex min-h-64 flex-1 items-center justify-center bg-sunken p-3 md:min-h-[60vh]">
        {isVideo && submission.file_url && !videoFailed ? (
          <video
            key={submission.id}
            controls
            preload="metadata"
            src={submission.file_url}
            poster={submission.preview_url ?? undefined}
            onError={() => setVideoFailed(true)}
            className="max-h-[65vh] max-w-full"
          />
        ) : submission.preview_url ? (
          <div className="space-y-2 text-center">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={submission.preview_url} alt={submission.filename} className="max-h-[65vh] max-w-full object-contain" />
            {videoFailed && <p className="text-sm text-muted">{t('viewer.videoFailed')}</p>}
          </div>
        ) : (
          <p className="text-sm text-muted">{t(videoFailed ? 'viewer.videoFailed' : 'viewer.noPreview')}</p>
        )}
      </div>

      <div className="shrink-0 space-y-4 p-5 md:w-72 md:border-l">
        <dl className="space-y-4">
          {admin && submission.submitter ? (
            <div>
              <dt className={label}>{t('viewer.sentBy')}</dt>
              <dd className="space-y-1">
                <p className={`${value} font-medium`}>{submission.submitter.name}</p>
                <SubmitterContact submitter={submission.submitter} />
              </dd>
            </div>
          ) : (
            <div>
              <dt className={label}>{t('viewer.sentBy')}</dt>
              <dd className={value}>{t('byGuest')}</dd>
            </div>
          )}
          <div>
            <dt className={label}>{t('viewer.sent')}</dt>
            <dd className={value}>{formatDateTime(submission.created_at, locale)}</dd>
          </div>
          <div>
            <dt className={label}>{t('viewer.size')}</dt>
            <dd className={value}>{formatBytes(submission.byte_size)}</dd>
          </div>
          {submission.reviewed_by && (
            <div>
              <dt className={label}>{t('viewer.reviewedBy')}</dt>
              <dd className={value}>{submission.reviewed_by}</dd>
            </div>
          )}
        </dl>
        {submission.purge_after && <p className="text-sm text-warning-text">{t('removedOn', { date: formatDateTime(submission.purge_after, locale) })}</p>}
        {submission.file_url && (
          <Button variant="secondary" size="sm" onClick={() => downloadFile(submission.file_url!, submission.filename)}>
            <ArrowDownTrayIcon className="h-4 w-4" aria-hidden />
            {t('viewer.download')}
          </Button>
        )}
      </div>
    </Modal>
  )
}
