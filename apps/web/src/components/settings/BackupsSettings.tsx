'use client'

import { useCallback, useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react'
import { useFormatter, useTranslations } from 'next-intl'
import { ExclamationTriangleIcon, KeyIcon } from '@heroicons/react/24/outline'

import { FormError, SelectField, TextField } from '@/components/forms/fields'
import Badge, { type BadgeTone } from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import { Panel } from '@/components/ui/Panel'
import Spinner, { LoadingBlock } from '@/components/ui/Spinner'
import { TABLE } from '@/components/ui/table'
import { api, apiErrorMessage } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'
import { formatBytes } from '@/lib/format'
import { toast } from '@/lib/toast'

type RunStatus = 'running' | 'succeeded' | 'failed'

interface BackupRun {
  id: number
  status: RunStatus
  trigger: 'scheduled' | 'manual' | 'cli'
  snapshot_id: string | null
  assets_count: number | null
  files_count: number | null
  files_copied: number | null
  bytes_copied: number | null
  total_bytes: number | null
  missing_count: number
  mismatched_count: number
  pruned_count: number
  error: string | null
  offsite_status: 'succeeded' | 'failed' | null
  offsite_error: string | null
  offsite_files_copied: number | null
  offsite_bytes_copied: number | null
  started_at: string
  finished_at: string | null
  requested_by: string | null
}

interface Snapshot {
  id: string
  created_at: string
  app_version: string
  assets: number | null
  files: number | null
  bytes: number
}

interface BackupsStatus {
  configured: boolean
  folder: string | null
  passphrase_set: boolean
  schedule: { hour: number | null; keep: number }
  next_run_at: string | null
  running: boolean
  last_success: BackupRun | null
  offsite: { configured: boolean; location: string | null; last_copied_at: string | null; last_snapshot_id: string | null }
  runs: BackupRun[]
  snapshots: Snapshot[]
  folder_error: string | null
}

const POLL_MS = 5000
const STATUS_TONES: Record<RunStatus, BadgeTone> = { running: 'accent', succeeded: 'success', failed: 'danger' }

/** The UTC hour at which local hour `local` falls today (the server schedules in UTC). */
function localToUtcHour(local: number): number {
  const d = new Date()
  d.setHours(local, 0, 0, 0)
  return d.getUTCHours()
}

function utcToLocalHour(utc: number): number {
  const d = new Date()
  d.setUTCHours(utc, 0, 0, 0)
  return d.getHours()
}

const code = (chunks: ReactNode) => <code className="rounded-thumb bg-sunken px-1 font-mono">{chunks}</code>

/**
 * Settings → Backups: when the last backup was made (and copied off-site), "Back up now",
 * the schedule, the history and the backups in the folder. The folder, passphrase and
 * off-site bucket are set on the server (`dcubby backup setup`, `dcubby backup offsite`),
 * and restoring is done there (`dcubby restore`).
 */
export default function BackupsSettings() {
  const t = useTranslations('settings.backups')
  const format = useFormatter()
  const [status, setStatus] = useState<BackupsStatus | null>(null)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [starting, setStarting] = useState(false)
  const wasRunning = useRef(false)

  const load = useCallback(async () => {
    try {
      const { data } = await api.get<BackupsStatus>(API_ENDPOINTS.BACKUPS.SHOW)
      setStatus(data)
      setLoadError(null)
    } catch (err) {
      setLoadError(apiErrorMessage(err, t('loadFailed')))
    }
  }, [t])

  useEffect(() => {
    load()
  }, [load])

  // While a backup runs, check on it; say how it went when it ends.
  useEffect(() => {
    if (!status) return
    if (wasRunning.current && !status.running) {
      const latest = status.runs[0]
      if (latest?.status === 'succeeded') toast.success(t('finished'))
      else if (latest?.status === 'failed') toast.error(t('failedToast'))
    }
    wasRunning.current = status.running
    if (!status.running) return
    const id = setInterval(load, POLL_MS)
    return () => clearInterval(id)
  }, [status, load, t])

  const backUpNow = async () => {
    setStarting(true)
    try {
      const { data } = await api.post<BackupsStatus>(API_ENDPOINTS.BACKUPS.CREATE)
      setStatus(data)
    } catch (err) {
      toast.error(apiErrorMessage(err, t('startFailed')))
      load()
    } finally {
      setStarting(false)
    }
  }

  const when = (iso: string | null) => (iso ? format.dateTime(new Date(iso), { dateStyle: 'medium', timeStyle: 'short' }) : '—')

  if (loadError) return <p className="text-sm text-danger-text">{loadError}</p>
  if (!status) return <LoadingBlock label={t('loading')} />

  if (!status.configured) {
    return (
      <Panel title={t('notSetUp.title')}>
        <div className="space-y-2 text-sm text-muted">
          <p>{t('notSetUp.body')}</p>
          <p>{t.rich('notSetUp.command', { code })}</p>
        </div>
      </Panel>
    )
  }

  const latest = status.runs[0]
  const latestFailed = latest?.status === 'failed'

  return (
    <>
      <Panel
        title={t('status.title')}
        actions={
          <Button onClick={backUpNow} loading={starting} disabled={status.running || starting}>
            {t('backUpNow')}
          </Button>
        }
      >
        <div className="space-y-4">
          <dl className="grid gap-x-6 gap-y-3 text-sm sm:grid-cols-[auto_1fr]">
            <dt className="text-subtle">{t('status.folder')}</dt>
            <dd className="break-all font-mono text-xs text-fg">{status.folder}</dd>
            <dt className="text-subtle">{t('status.last')}</dt>
            <dd className="text-fg">
              {status.last_success ? (
                <>
                  {when(status.last_success.started_at)}
                  <span className="ml-2 text-muted">
                    {t('status.lastDetail', {
                      assets: status.last_success.assets_count ?? 0,
                      size: formatBytes(status.last_success.total_bytes ?? 0),
                    })}
                  </span>
                </>
              ) : (
                <span className="text-muted">{t('status.none')}</span>
              )}
            </dd>
            <dt className="text-subtle">{t('status.offsite')}</dt>
            <dd className="text-fg">
              {status.offsite.configured ? (
                <>
                  <span className="break-all font-mono text-xs">{status.offsite.location}</span>
                  <span className="ml-2 text-muted">
                    {status.offsite.last_copied_at ? t('status.offsiteLast', { when: when(status.offsite.last_copied_at) }) : t('status.offsiteNever')}
                  </span>
                </>
              ) : (
                <span className="text-muted">{t.rich('status.offsiteNotSetUp', { code })}</span>
              )}
            </dd>
            <dt className="text-subtle">{t('status.next')}</dt>
            <dd className="text-fg">{status.next_run_at ? when(status.next_run_at) : <span className="text-muted">{t('status.notScheduled')}</span>}</dd>
          </dl>

          {status.running && (
            <p role="status" className="flex items-center gap-2 text-sm text-muted">
              <Spinner size="sm" />
              {t('status.running')}
            </p>
          )}
          {!status.running && latestFailed && (
            <FormError message={t('status.lastFailed', { when: when(latest.finished_at), error: latest.error ?? '' })} />
          )}
          {!status.running && latest?.status === 'succeeded' && latest.offsite_status === 'failed' && (
            <FormError message={t('status.offsiteFailed', { error: latest.offsite_error ?? '' })} />
          )}
          {status.folder_error && <FormError message={status.folder_error} />}

          <div className="flex gap-2 rounded-card bg-warning-subtle p-3 text-sm text-fg">
            <KeyIcon className="h-5 w-5 shrink-0 text-warning-text" aria-hidden />
            <p>{t('passphrase')}</p>
          </div>
        </div>
      </Panel>

      <ScheduleForm schedule={status.schedule} onSaved={setStatus} />

      <Panel title={t('history.title')} description={t('history.description')} padded={false}>
        {status.runs.length === 0 ? (
          <p className="px-5 py-4 text-sm text-muted">{t('history.empty')}</p>
        ) : (
          <div className="overflow-x-auto">
            <table className={TABLE.table}>
              <thead className={TABLE.head}>
                <tr>
                  <th className={TABLE.th}>{t('history.started')}</th>
                  <th className={TABLE.th}>{t('history.how')}</th>
                  <th className={TABLE.th}>{t('history.result')}</th>
                  <th className={`${TABLE.th} text-right`}>{t('history.copied')}</th>
                  <th className={TABLE.th}>{t('history.details')}</th>
                </tr>
              </thead>
              <tbody className={TABLE.body}>
                {status.runs.map((run) => (
                  <tr key={run.id} className={TABLE.row}>
                    <td className={TABLE.tdMeta}>{when(run.started_at)}</td>
                    <td className={TABLE.td}>
                      {t(`trigger.${run.trigger}`)}
                      {run.requested_by && <span className="ml-1 text-muted">({run.requested_by})</span>}
                    </td>
                    <td className={TABLE.td}>
                      <span className="flex flex-wrap gap-1">
                        <Badge tone={STATUS_TONES[run.status]}>{t(`result.${run.status}`)}</Badge>
                        {run.offsite_status && (
                          <Badge tone={run.offsite_status === 'succeeded' ? 'success' : 'warning'}>{t(`offsite.${run.offsite_status}`)}</Badge>
                        )}
                      </span>
                    </td>
                    <td className={`${TABLE.tdMeta} text-right`}>
                      {run.status === 'succeeded' ? t('history.copiedValue', { files: run.files_copied ?? 0, size: formatBytes(run.bytes_copied ?? 0) }) : '—'}
                    </td>
                    <td className={`${TABLE.td} max-w-md text-xs`}>
                      <RunDetails run={run} />
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Panel>

      <Panel
        title={t('snapshots.title')}
        description={
          <>
            {t.rich('snapshots.description', { code })}
            {status.offsite.configured && <> {t.rich('snapshots.offsiteHint', { code })}</>}
          </>
        }
        padded={false}
      >
        {status.snapshots.length === 0 ? (
          <p className="px-5 py-4 text-sm text-muted">{t('snapshots.empty')}</p>
        ) : (
          <div className="overflow-x-auto">
            <table className={TABLE.table}>
              <thead className={TABLE.head}>
                <tr>
                  <th className={TABLE.th}>{t('snapshots.id')}</th>
                  <th className={TABLE.th}>{t('snapshots.made')}</th>
                  <th className={TABLE.th}>{t('snapshots.version')}</th>
                  <th className={`${TABLE.th} text-right`}>{t('snapshots.assets')}</th>
                  <th className={`${TABLE.th} text-right`}>{t('snapshots.size')}</th>
                </tr>
              </thead>
              <tbody className={TABLE.body}>
                {status.snapshots.map((s) => (
                  <tr key={s.id} className={TABLE.row}>
                    <td className={`${TABLE.td} font-mono text-xs`}>{s.id}</td>
                    <td className={TABLE.tdMeta}>{when(s.created_at)}</td>
                    <td className={TABLE.tdMeta}>{s.app_version}</td>
                    <td className={`${TABLE.tdMeta} text-right`}>{(s.assets ?? 0).toLocaleString()}</td>
                    <td className={`${TABLE.tdMeta} text-right`}>{formatBytes(s.bytes)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Panel>
    </>
  )
}

function RunDetails({ run }: { run: BackupRun }) {
  const t = useTranslations('settings.backups.history')
  if (run.status === 'failed') return <span className="break-words text-danger-text">{run.error}</span>
  if (run.status === 'running') return <span className="text-muted">{t('inProgress')}</span>
  const notes: string[] = []
  if (run.mismatched_count > 0) notes.push(t('mismatched', { count: run.mismatched_count }))
  if (run.missing_count > 0) notes.push(t('missing', { count: run.missing_count }))
  if (run.pruned_count > 0) notes.push(t('pruned', { count: run.pruned_count }))
  if (run.offsite_status === 'failed') notes.push(t('offsiteError', { error: run.offsite_error ?? '' }))
  if (notes.length === 0) return <span className="font-mono text-muted">{run.snapshot_id}</span>
  const warn = run.mismatched_count > 0 || run.offsite_status === 'failed'
  return (
    <span className={warn ? 'flex gap-1 break-words text-warning-text' : 'text-muted'}>
      {warn && <ExclamationTriangleIcon className="h-4 w-4 shrink-0" aria-hidden />}
      {notes.join(' · ')}
    </span>
  )
}

function ScheduleForm({ schedule, onSaved }: { schedule: BackupsStatus['schedule']; onSaved: (s: BackupsStatus) => void }) {
  const t = useTranslations('settings.backups.schedule')
  const format = useFormatter()
  const initialHour = schedule.hour === null ? '' : String(utcToLocalHour(schedule.hour))
  const [hour, setHour] = useState(initialHour)
  const [keep, setKeep] = useState(String(schedule.keep))
  const [error, setError] = useState<string | null>(null)
  const [saving, setSaving] = useState(false)
  const dirty = hour !== initialHour || keep !== String(schedule.keep)

  const label = (h: number) => {
    const d = new Date()
    d.setHours(h, 0, 0, 0)
    return format.dateTime(d, { hour: 'numeric', minute: '2-digit' })
  }

  const onSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setSaving(true)
    setError(null)
    try {
      const { data } = await api.patch<BackupsStatus>(API_ENDPOINTS.BACKUPS.SCHEDULE, {
        schedule: { hour: hour === '' ? null : localToUtcHour(Number(hour)), keep: Number(keep) },
      })
      onSaved(data)
      toast.success(t('saved'))
    } catch (err) {
      setError(apiErrorMessage(err, t('saveFailed')))
    } finally {
      setSaving(false)
    }
  }

  return (
    <Panel title={t('title')} description={t('description')}>
      <form onSubmit={onSubmit} className="space-y-4">
        <FormError message={error} />
        <div className="grid gap-4 sm:grid-cols-2">
          <SelectField label={t('when')} hint={t('whenHint')} name="backup-hour" value={hour} onChange={(e) => setHour(e.target.value)}>
            <option value="">{t('off')}</option>
            {Array.from({ length: 24 }, (_, h) => (
              <option key={h} value={String(h)}>
                {t('daily', { time: label(h) })}
              </option>
            ))}
          </SelectField>
          <TextField
            label={t('keep')}
            hint={t('keepHint')}
            name="backup-keep"
            type="number"
            min={1}
            max={365}
            required
            value={keep}
            onChange={(e) => setKeep(e.target.value)}
          />
        </div>
        <Button type="submit" loading={saving} disabled={!dirty}>
          {t('save')}
        </Button>
      </form>
    </Panel>
  )
}
