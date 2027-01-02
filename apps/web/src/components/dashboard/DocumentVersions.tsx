'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import { useLocale, useTranslations } from 'next-intl'
import {
  ArrowDownOnSquareIcon,
  ArrowDownTrayIcon,
  ArrowUpOnSquareIcon,
  ArrowUturnLeftIcon,
  ClockIcon,
  DocumentIcon,
  EyeIcon,
  LockClosedIcon,
  LockOpenIcon,
  TrashIcon,
} from '@heroicons/react/24/outline'

import HelpLink from '@/components/help/HelpLink'
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import Badge from '@/components/ui/Badge'
import { Button, IconButton } from '@/components/ui/Button'
import { useAuth } from '@/hooks/useAuth'
import { useDownloadSettings } from '@/hooks/useDownloadSettings'
import { apiErrorMessage } from '@/lib/api'
import { canWrite, isAdmin } from '@/lib/auth/permissions'
import type { Asset } from '@/lib/dam/types'
import { apiErrorCode, isCheckedOut, isCheckedOutBy, personName, refusalKey, versionsApi, type DocumentVersion } from '@/lib/documentVersions'
import { formatDateTime } from '@/lib/format'
import toast from '@/lib/toast'
import type { UploadedFile } from '@/lib/uploads'

import { formatFileSize } from './assetUtils'
import CheckInDialog from './CheckInDialog'
import FileDropArea from './FileDropArea'
import FileUpload from './FileUpload'

type Confirming = { action: 'restore' | 'delete'; version: DocumentVersion } | { action: 'release' }

interface DocumentVersionsProps {
  asset: Asset
  /** The document changed: a newer copy of it. */
  onChange: (asset: Asset) => void
  /** Loads the document again and shows it. */
  onReload: () => Promise<unknown>
  onPreview: (url: string) => void
  /** Shows another asset in the details. */
  onOpenAsset: (assetId: string) => void
  /** The library behind the details should reload. */
  onLibraryChange?: () => void
}

/** In the details of a document or design file: who has it checked out, and its versions. */
export default function DocumentVersions({ asset, onChange, onReload, onPreview, onOpenAsset, onLibraryChange }: DocumentVersionsProps) {
  const t = useTranslations('assets.versions')
  const tAssets = useTranslations('assets')
  const tCommon = useTranslations('common')
  const locale = useLocale()
  const { user } = useAuth()
  const { downloadAsset } = useDownloadSettings()
  const [versions, setVersions] = useState<DocumentVersion[] | null>(null)
  const [loadFailed, setLoadFailed] = useState(false)
  const [busy, setBusy] = useState<'checkOut' | 'release' | null>(null)
  const [checkingIn, setCheckingIn] = useState(false)
  const [uploadingNew, setUploadingNew] = useState<{ file: File; release: boolean } | null>(null)
  const [confirming, setConfirming] = useState<Confirming | null>(null)
  const [confirmBusy, setConfirmBusy] = useState(false)
  const shownId = useRef<string | null>(asset.id)

  const attrs = asset.attributes
  const mayWrite = canWrite(user)
  const checkedOut = isCheckedOut(asset)
  const mine = isCheckedOutBy(asset, user)
  const mayCheckIn = mayWrite && (!checkedOut || mine)
  const mayRelease = mine || (checkedOut && isAdmin(user))
  const holder = personName(attrs.checked_out_by) || t('someone')
  const busyAny = busy !== null || confirmBusy

  const loadVersions = useCallback(async () => {
    try {
      const list = await versionsApi.list(asset.id)
      if (shownId.current !== asset.id) return
      setVersions(list)
      setLoadFailed(false)
    } catch {
      if (shownId.current === asset.id) setLoadFailed(true)
    }
  }, [asset.id])

  useEffect(() => {
    shownId.current = asset.id
    setVersions(null)
    return () => {
      shownId.current = null
    }
  }, [asset.id])

  // Again after each change; the latest version's picture is the asset's.
  useEffect(() => {
    void loadVersions()
  }, [loadVersions, attrs.version, attrs.thumbnail_url])

  /** Says why an action failed, and shows the document as it is now: someone else may have been first. */
  const failed = (error: unknown, fallback: string) => {
    const key = refusalKey(apiErrorCode(error))
    toast.error(key ? t(`errors.${key}`, { name: attrs.name }) : apiErrorMessage(error, fallback))
    if (!key) return
    onReload().catch(() => undefined)
    void loadVersions()
    onLibraryChange?.()
  }

  const download = async (version?: number) => {
    if (!(await downloadAsset(asset, version))) toast.error(tAssets('download.noUrl'))
  }

  const checkOut = async () => {
    setBusy('checkOut')
    try {
      const next = await versionsApi.checkOut(asset.id)
      onChange(next)
      onLibraryChange?.()
      // Downloads what was checked out, should a version have been added since this was opened.
      if (await downloadAsset(next)) toast.success(t('toasts.checkedOut'))
      else toast.error(tAssets('download.noUrl'))
    } catch (error) {
      failed(error, t('toasts.failed'))
    } finally {
      setBusy(null)
    }
  }

  const release = async () => {
    setBusy('release')
    try {
      const next = await versionsApi.release(asset.id)
      // By now the details may show the file that was uploaded instead.
      if (shownId.current === asset.id) onChange(next)
      onLibraryChange?.()
      toast.success(t('toasts.released'))
    } catch (error) {
      failed(error, t('toasts.failed'))
    } finally {
      setBusy(null)
    }
  }

  const checkedIn = ({ duplicate, version }: UploadedFile) => {
    setCheckingIn(false)
    if (duplicate) toast.info(t('toasts.unchanged'))
    else toast.success(t('toasts.checkedIn', { number: version ?? (attrs.version ?? 1) + 1 }))
    const reload = () => {
      // The details may have been closed, or show another asset by now.
      if (shownId.current === asset.id) onReload().catch(() => undefined)
      onLibraryChange?.()
    }
    reload()
    // Its picture is made in the background.
    if (!duplicate) for (const delay of [3000, 8000]) setTimeout(reload, delay)
  }

  const confirm = async () => {
    if (!confirming) return
    if (confirming.action === 'release') {
      setConfirming(null)
      return release()
    }
    const { action, version } = confirming
    setConfirmBusy(true)
    try {
      if (action === 'restore') {
        const next = await versionsApi.restore(asset.id, version.number)
        onChange(next)
        toast.success(t('toasts.restored', { number: version.number, next: next.attributes.version ?? version.number }))
        onLibraryChange?.()
      } else {
        await versionsApi.remove(asset.id, version.number)
        toast.success(t('toasts.deleted', { number: version.number }))
      }
      await loadVersions()
    } catch (error) {
      failed(error, t('toasts.failed'))
    } finally {
      setConfirmBusy(false)
      setConfirming(null)
    }
  }

  const since = attrs.checked_out_at ? formatDateTime(attrs.checked_out_at, locale) : ''

  return (
    <section>
      <div className="mb-2 flex flex-wrap items-center justify-between gap-2">
        <h4 className="flex items-center gap-1.5 text-sm font-semibold text-fg">
          <ClockIcon className="h-4 w-4 text-subtle" aria-hidden />
          {t('title')}
        </h4>
        <HelpLink topic="document-versions" />
      </div>

      <div
        className={`mb-3 flex flex-wrap items-center justify-between gap-3 rounded-card border p-3 ${
          mine ? 'border-accent-line bg-accent-subtle' : checkedOut ? 'border-transparent bg-warning-subtle' : 'bg-surface'
        }`}
      >
        <p className={`flex min-w-0 flex-1 basis-56 items-start gap-2 text-sm ${mine ? 'text-accent-text' : checkedOut ? 'text-warning-text' : 'text-muted'}`}>
          {checkedOut && <LockClosedIcon className="mt-0.5 h-4 w-4 shrink-0" aria-hidden />}
          <span className="min-w-0 break-words">
            {mine
              ? t('status.you', { since, number: attrs.checked_out_version ?? 1 })
              : checkedOut
                ? t('status.other', { name: holder, since, number: attrs.checked_out_version ?? 1 })
                : t(mayWrite ? 'status.none' : 'status.noneViewer')}
          </span>
        </p>
        {(mayCheckIn || mayRelease) && (
          <div className="flex flex-wrap items-center gap-2">
            {mayRelease && (
              <Button variant="secondary" size="sm" onClick={() => (mine ? release() : setConfirming({ action: 'release' }))} disabled={busyAny} loading={busy === 'release'}>
                <LockOpenIcon className="h-4 w-4" aria-hidden />
                {t('release')}
              </Button>
            )}
            {mayCheckIn && !mine && (
              <Button size="sm" onClick={checkOut} disabled={busyAny} loading={busy === 'checkOut'} title={t('checkOutHint')}>
                <ArrowDownOnSquareIcon className="h-4 w-4" aria-hidden />
                {t('checkOut')}
              </Button>
            )}
            {mayCheckIn && (
              <Button variant={mine ? 'primary' : 'secondary'} size="sm" onClick={() => setCheckingIn(true)} disabled={busyAny} title={t('checkInHint')}>
                <ArrowUpOnSquareIcon className="h-4 w-4" aria-hidden />
                {t('checkIn')}
              </Button>
            )}
          </div>
        )}
      </div>

      {loadFailed ? (
        <div className="flex items-center gap-3">
          <p className="text-sm text-muted">{t('loadFailed')}</p>
          <Button variant="ghost" size="sm" onClick={() => void loadVersions()}>
            {tAssets('tryAgain')}
          </Button>
        </div>
      ) : versions === null ? (
        <p className="text-sm text-muted">{t('loading')}</p>
      ) : (
        <ul className="divide-y divide-line rounded-card border bg-surface">
          {versions.map((version) => {
            const person = personName(version.user)
            return (
              <li key={version.number} className="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2 sm:flex-nowrap">
                <span className="flex h-12 w-12 shrink-0 items-center justify-center overflow-hidden rounded-thumb bg-sunken">
                  {version.thumbnail_url ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={version.thumbnail_url} alt="" className="h-full w-full object-cover" />
                  ) : (
                    <DocumentIcon className="h-5 w-5 text-subtle" aria-hidden />
                  )}
                </span>
                <div className="min-w-0 flex-1">
                  <p className="flex flex-wrap items-center gap-2 text-sm font-medium text-fg">
                    <span>{t('number', { number: version.number })}</span>
                    {version.current && <Badge tone="accent">{t('latest')}</Badge>}
                    {version.restored_from && <span className="text-xs font-normal text-subtle">{t('restoredFrom', { number: version.restored_from })}</span>}
                  </p>
                  {version.note && <p className="text-sm break-words whitespace-pre-line text-muted">{version.note}</p>}
                  <p className="text-meta">{[formatDateTime(version.created_at, locale), person, formatFileSize(version.byte_size)].filter(Boolean).join(' · ')}</p>
                </div>
                <div className="ml-auto flex shrink-0 items-center">
                  {version.preview_url && (
                    <IconButton size="sm" aria-label={t('previewVersion', { number: version.number })} title={t('preview')} onClick={() => onPreview(version.preview_url!)}>
                      <EyeIcon className="h-4 w-4" aria-hidden />
                    </IconButton>
                  )}
                  <IconButton
                    size="sm"
                    aria-label={t('downloadVersion', { number: version.number })}
                    title={tAssets('details.actions.download')}
                    onClick={() => download(version.current ? undefined : version.number)}
                  >
                    <ArrowDownTrayIcon className="h-4 w-4" aria-hidden />
                  </IconButton>
                  {!version.current && mayCheckIn && (
                    <IconButton
                      size="sm"
                      aria-label={t('restoreVersion', { number: version.number })}
                      title={t('restore')}
                      onClick={() => setConfirming({ action: 'restore', version })}
                      disabled={busyAny}
                    >
                      <ArrowUturnLeftIcon className="h-4 w-4" aria-hidden />
                    </IconButton>
                  )}
                  {!version.current && isAdmin(user) && (
                    <IconButton
                      size="sm"
                      variant="danger-ghost"
                      aria-label={t('deleteVersion', { number: version.number })}
                      title={tAssets('details.actions.delete')}
                      onClick={() => setConfirming({ action: 'delete', version })}
                      disabled={busyAny}
                    >
                      <TrashIcon className="h-4 w-4" aria-hidden />
                    </IconButton>
                  )}
                </div>
              </li>
            )
          })}
        </ul>
      )}

      {checkingIn && (
        <CheckInDialog
          asset={asset}
          onClose={() => setCheckingIn(false)}
          onCheckedIn={checkedIn}
          onUploadAsNew={(file, releaseToo) => {
            setCheckingIn(false)
            setUploadingNew({ file, release: releaseToo })
          }}
          onStale={() => {
            onReload().catch(() => undefined)
            void loadVersions()
          }}
        />
      )}
      {uploadingNew && (
        <FileDropArea>
          <FileUpload
            initialFiles={[uploadingNew.file]}
            onClose={() => setUploadingNew(null)}
            onUploadSuccess={() => onLibraryChange?.()}
            onUploadComplete={() => {
              if (uploadingNew.release) void release()
            }}
            onDuplicates={([file]) => {
              toast.info(tAssets('upload.alreadyInLibrary.title'))
              onOpenAsset(String(file.assetId))
            }}
          />
        </FileDropArea>
      )}
      <ConfirmDialog
        open={confirming !== null}
        danger={confirming?.action === 'delete'}
        title={
          confirming?.action === 'restore'
            ? t('confirm.restoreTitle', { number: confirming.version.number })
            : confirming?.action === 'delete'
              ? t('confirm.deleteTitle', { number: confirming.version.number })
              : t('confirm.releaseTitle', { name: holder })
        }
        body={
          confirming?.action === 'restore'
            ? t('confirm.restoreBody', { number: confirming.version.number, next: (attrs.version ?? 1) + 1 })
            : confirming?.action === 'delete'
              ? t('confirm.deleteBody')
              : t('confirm.releaseBody', { name: holder })
        }
        confirmLabel={confirming?.action === 'restore' ? t('restore') : confirming?.action === 'delete' ? tAssets('details.actions.delete') : t('release')}
        cancelLabel={tCommon('cancel')}
        loading={confirmBusy}
        onCancel={() => setConfirming(null)}
        onConfirm={confirm}
      />
    </section>
  )
}
