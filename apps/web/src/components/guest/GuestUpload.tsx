'use client'

import { useEffect, useRef, useState } from 'react'
import { useTranslations } from 'next-intl'
import { CheckCircleIcon, ExclamationTriangleIcon, PhotoIcon } from '@heroicons/react/24/outline'

import { Button } from '@/components/ui/Button'
import { formatBytes } from '@/lib/format'
import { guestApi, GuestApiError, type GuestEvent } from '@/lib/guest/api'
import { GuestUploader, type UploadItem } from '@/lib/guest/uploads'

const FILE_ERRORS = ['too_big', 'invalid', 'not_media', 'refused', 'empty', 'too_many_files', 'unreadable', 'server_full', 'not_processed'] as const
/** Sending these again would fail again. */
const HOPELESS = ['too_big', 'not_media', 'refused', 'empty']

/** Choosing files and watching them being sent. */
export default function GuestUpload({ event, token, name, onSignedOut }: { event: GuestEvent; token: string; name: string; onSignedOut: () => void }) {
  const t = useTranslations('guest')
  const input = useRef<HTMLInputElement>(null)
  const uploader = useRef<GuestUploader | null>(null)
  const [items, setItems] = useState<UploadItem[]>([])
  /** Files that arrived before this visit. */
  const [earlier, setEarlier] = useState(0)
  const maxFileSize = event.max_file_size

  useEffect(() => {
    const current = new GuestUploader({ api: guestApi, token, maxFileSize, onChange: setItems, onSignedOut })
    uploader.current = current
    let ignore = false
    guestApi
      .submissions(token)
      .then((submissions) => {
        if (!ignore) setEarlier(submissions.filter((s) => s.status === 'sent' || s.status === 'processing').length)
      })
      .catch((error) => {
        if (!ignore && error instanceof GuestApiError && error.code === 'signed_out') onSignedOut()
      })

    const onVisible = () => document.visibilityState === 'visible' && current.resume()
    window.addEventListener('online', current.resume)
    document.addEventListener('visibilitychange', onVisible)
    return () => {
      ignore = true
      current.stop()
      window.removeEventListener('online', current.resume)
      document.removeEventListener('visibilitychange', onVisible)
    }
  }, [token, maxFileSize, onSignedOut])

  const sending = items.some((item) => item.status === 'waiting' || item.status === 'sending' || item.status === 'paused')
  useKeepAwake(sending)

  const arrived = items.filter((item) => item.status === 'sent' || item.status === 'checking').length
  const failed = items.filter((item) => item.status === 'failed').length
  const wanted = items.filter((item) => item.status !== 'failed')
  const allSent = !sending && failed === 0
  const totalBytes = wanted.reduce((sum, item) => sum + item.size, 0)
  const percent = totalBytes ? Math.floor((wanted.reduce((sum, item) => sum + item.sentBytes, 0) / totalBytes) * 100) : 0

  const errorText = (code: string | null) => {
    const key = FILE_ERRORS.find((known) => known === code) ?? 'other'
    return t(`fileErrors.${key}`, { size: formatBytes(maxFileSize), files: event.max_files })
  }

  return (
    <div className="space-y-4">
      <h2 className="text-lg font-semibold text-fg">{t('upload.title')}</h2>
      <p className="text-sm break-words text-muted">{t('upload.hello', { name, organization: event.organization })}</p>

      {/* image/* and video/* together open the phone's photo picker, not its file browser. */}
      <input
        ref={input}
        type="file"
        accept="image/*,video/*"
        multiple
        className="hidden"
        aria-label={t('upload.choose')}
        onChange={(e) => {
          // Copied first: clearing the input, so the same file can be chosen again, empties its list.
          const files = Array.from(e.target.files ?? [])
          e.target.value = ''
          uploader.current?.add(files)
        }}
      />
      <Button onClick={() => input.current?.click()} variant={items.length ? 'secondary' : 'primary'} className="min-h-12 w-full">
        <PhotoIcon className="h-5 w-5" aria-hidden />
        {items.length ? t('upload.chooseMore') : t('upload.choose')}
      </Button>
      <p className="text-xs text-subtle">
        {t('upload.limits', { files: event.max_files, size: formatBytes(maxFileSize) })} {earlier > 0 && t('upload.earlier', { count: earlier })}
      </p>

      {items.length > 0 && (
        <section className="space-y-3">
          <div className="space-y-2">
            <p role="status" className="flex items-center gap-2 text-sm font-semibold text-fg">
              {allSent && <CheckCircleIcon className="h-5 w-5 text-success-text" aria-hidden />}
              {allSent ? t('upload.allSent') : t('upload.progress', { done: arrived, total: items.length })}
            </p>
            {sending && (
              <>
                <div role="progressbar" aria-label={t('upload.status.sending')} aria-valuemin={0} aria-valuemax={100} aria-valuenow={percent} className="h-2 overflow-hidden rounded-full bg-sunken">
                  <div className="h-full bg-accent" style={{ width: `${percent}%` }} />
                </div>
                <p className="text-sm text-muted">{items.some((item) => item.status === 'paused') ? t('upload.offline') : t('upload.keepOpen')}</p>
              </>
            )}
            {failed > 0 && (
              <p className="flex items-center gap-2 text-sm text-danger-text">
                <ExclamationTriangleIcon className="h-5 w-5" aria-hidden />
                {t('upload.someFailed', { count: failed })}
              </p>
            )}
          </div>
          <ul className="divide-y divide-line">
            {items.map((item) => (
              <li key={item.key} className="flex items-center justify-between gap-3 py-2.5">
                <div className="min-w-0">
                  <p className="truncate text-sm text-fg">{item.name}</p>
                  <p className={item.status === 'failed' ? 'text-xs text-danger-text' : 'text-meta'}>{item.status === 'failed' ? errorText(item.error) : formatBytes(item.size)}</p>
                </div>
                {item.status === 'failed' && !HOPELESS.includes(item.error ?? '') ? (
                  <Button variant="secondary" size="sm" className="min-h-10" aria-label={t('upload.retryFile', { name: item.name })} onClick={() => uploader.current?.retry(item.key)}>
                    {t('upload.retry')}
                  </Button>
                ) : (
                  <span className="text-meta shrink-0">
                    {item.status === 'sending' && item.size > 0 ? `${Math.floor((item.sentBytes / item.size) * 100)}%` : t(`upload.status.${item.status}`)}
                  </span>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  )
}

/** While files are being sent: keeps the phone from locking (which pauses it), and asks before leaving. */
function useKeepAwake(active: boolean) {
  useEffect(() => {
    if (!active) return
    let lock: WakeLockSentinel | null = null
    let ended = false
    // The browser drops the lock whenever the page is hidden.
    const acquire = async () => {
      if (document.visibilityState !== 'visible' || !('wakeLock' in navigator)) return
      try {
        const next = await navigator.wakeLock.request('screen')
        if (ended) void next.release()
        else lock = next
      } catch {
        // Refused, for example in low power mode: the page still says to keep it open.
      }
    }
    const warn = (e: BeforeUnloadEvent) => e.preventDefault()
    void acquire()
    document.addEventListener('visibilitychange', acquire)
    window.addEventListener('beforeunload', warn)
    return () => {
      ended = true
      void lock?.release()
      document.removeEventListener('visibilitychange', acquire)
      window.removeEventListener('beforeunload', warn)
    }
  }, [active])
}
