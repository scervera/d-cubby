'use client'

import { useRef, useState } from 'react'
import { useTranslations } from 'next-intl'
import { DocumentIcon, ExclamationTriangleIcon } from '@heroicons/react/24/outline'

import { CheckField, FormError, TextAreaField } from '@/components/forms/fields'
import { Button } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import { useAppConfig } from '@/hooks/useAppConfig'
import { useAuth } from '@/hooks/useAuth'
import { formatDamMaxFileSizeLabel, isDamFileTooLarge } from '@/lib/damUploadLimits'
import type { Asset } from '@/lib/dam/types'
import { isCheckedOutBy, isNameOf, refusalKey } from '@/lib/documentVersions'
import { documentFoldersFromDrop, filesFromDrop } from '@/lib/droppedFiles'
import { canUpload } from '@/lib/fileTypes'
import toast from '@/lib/toast'
import { UploadError, uploadInPieces, type UploadedFile, type UploadState } from '@/lib/uploads'

import { formatFileSize } from './assetUtils'
import FileDropArea from './FileDropArea'

interface CheckInDialogProps {
  asset: Asset
  onClose: () => void
  onCheckedIn: (result: UploadedFile) => void
  /** The file has another name: add it to the library by itself. release: and give up the checkout. */
  onUploadAsNew: (file: File, release: boolean) => void
  /** The server refused: the document has changed since it was opened. */
  onStale: () => void
}

/**
 * Adds an edited file as a document's next version. The file must have the document's name; one
 * with another name can only be added as a file of its own.
 */
export default function CheckInDialog({ asset, onClose, onCheckedIn, onUploadAsNew, onStale }: CheckInDialogProps) {
  const t = useTranslations('assets.versions')
  const tAssets = useTranslations('assets')
  const tCommon = useTranslations('common')
  const { user } = useAuth()
  const { config } = useAppConfig()
  const maxSizeGB = config?.max_file_size_gb ?? null
  const input = useRef<HTMLInputElement>(null)
  const [file, setFile] = useState<File | null>(null)
  const [note, setNote] = useState('')
  const [releaseToo, setReleaseToo] = useState(true)
  /** Why the chosen file can't be used. */
  const [fileError, setFileError] = useState<string | null>(null)
  /** Why the last try failed: it may be tried again. */
  const [error, setError] = useState<string | null>(null)
  /** A version was added since this person started: its number. */
  const [newerVersion, setNewerVersion] = useState<number | null>(null)
  const [state, setState] = useState<UploadState | null>(null)
  const [percent, setPercent] = useState(0)

  const attrs = asset.attributes
  const expected = attrs.download_filename || attrs.filename || attrs.name
  const mine = isCheckedOutBy(asset, user)
  // Of the version on screen when the dialog opened, or the one this person checked out.
  const [baseVersion] = useState((mine ? attrs.checked_out_version : attrs.version) ?? undefined)
  const sending = state !== null
  const otherName = file !== null && !isNameOf(asset, file.name)

  const choose = (chosen: File | undefined) => {
    if (!chosen || sending) return
    setNewerVersion(null)
    setFile(chosen)
    setError(null)
    if (isDamFileTooLarge(chosen.size, maxSizeGB)) setFileError(tAssets('upload.fileTooLarge', { maxSize: formatDamMaxFileSizeLabel(maxSizeGB) ?? '' }))
    else if (!canUpload(chosen)) setFileError(tAssets('upload.fileTypeNotSupported'))
    else setFileError(null)
  }

  const drop = (dataTransfer: DataTransfer) => {
    for (const { name, message } of documentFoldersFromDrop(dataTransfer)) toast.error(tAssets(message, { name }))
    choose(filesFromDrop(dataTransfer)[0])
  }

  const checkIn = async () => {
    if (!file) return
    setError(null)
    setPercent(0)
    setState('sending')
    try {
      const result = await uploadInPieces(
        file,
        { checkIn: { assetId: asset.id, note: note.trim(), baseVersion: newerVersion ?? baseVersion } },
        { onState: setState, onProgress: (sent) => setPercent(file.size ? Math.round((sent * 100) / file.size) : 100) },
      )
      onCheckedIn(result)
    } catch (failure) {
      setState(null)
      const refused = failure instanceof UploadError ? failure : null
      if (refused?.code === 'newer_version' && refused.currentVersion) {
        setNewerVersion(refused.currentVersion)
        onStale()
        return
      }
      const key = refusalKey(refused?.code)
      if (key) {
        setError(t(`errors.${key}`, { name: expected }))
        onStale()
      } else if (refused?.code === 'network' || refused?.code === 'timeout') setError(tAssets('upload.connectionLost'))
      else setError(refused?.message || tAssets('upload.uploadFailed'))
    }
  }

  return (
    <FileDropArea onDrop={drop}>
      <Modal
        title={t('checkInTitle', { name: attrs.name })}
        onClose={onClose}
        dismissable={!sending}
        footer={
          <>
            <Button variant="secondary" onClick={onClose} disabled={sending}>
              {tCommon('cancel')}
            </Button>
            {otherName ? (
              <Button onClick={() => file && onUploadAsNew(file, mine && releaseToo)} disabled={!!fileError}>
                {t('uploadAsNew')}
              </Button>
            ) : (
              <Button onClick={checkIn} disabled={!file || !!fileError} loading={sending}>
                {newerVersion ? t('checkInAnyway') : t('checkIn')}
              </Button>
            )}
          </>
        }
      >
        <div className="space-y-4">
          <p className="text-sm text-muted">{t('checkInBody', { name: expected })}</p>

          <div className="flex items-center gap-3 rounded-card border-2 border-dashed border-line-strong bg-sunken p-4">
            <DocumentIcon className="h-8 w-8 shrink-0 text-subtle" aria-hidden />
            <div className="min-w-0 flex-1">
              {file ? (
                <>
                  <p className="truncate text-sm text-fg" title={file.name}>
                    {file.name}
                  </p>
                  <p className="text-meta">{formatFileSize(file.size)}</p>
                </>
              ) : (
                <p className="text-sm text-muted">{t('dropHint')}</p>
              )}
            </div>
            <Button variant="secondary" size="sm" onClick={() => input.current?.click()} disabled={sending}>
              {file ? t('chooseAnother') : t('chooseFile')}
            </Button>
          </div>
          {/* No accept: a file with the wrong name or type gets an explanation instead of being greyed out. */}
          <input
            ref={input}
            type="file"
            className="hidden"
            onChange={(e) => {
              choose(e.target.files?.[0])
              e.target.value = ''
            }}
          />

          {otherName && file ? (
            <div role="alert" className="space-y-3 rounded-control bg-warning-subtle p-3 text-sm text-warning-text">
              <div className="flex gap-2">
                <ExclamationTriangleIcon className="h-5 w-5 shrink-0" aria-hidden />
                <div className="min-w-0 space-y-1">
                  <p className="font-medium">{t('otherName.title')}</p>
                  <p className="break-words">{t('otherName.body', { file: file.name, name: expected })}</p>
                </div>
              </div>
              {mine && (
                <CheckField checked={releaseToo} onChange={(e) => setReleaseToo(e.target.checked)} label={t('otherName.release', { name: expected })} />
              )}
            </div>
          ) : (
            <TextAreaField
              label={t('note')}
              hint={t('noteHint')}
              name="version-note"
              rows={2}
              maxLength={2000}
              value={note}
              onChange={(e) => setNote(e.target.value)}
              disabled={sending}
            />
          )}

          {newerVersion && !sending && (
            <div role="alert" className="rounded-control bg-warning-subtle p-3 text-sm text-warning-text">
              {t('newer', { number: newerVersion, base: baseVersion ?? 1, next: newerVersion + 1 })}
            </div>
          )}
          {sending && (
            <div>
              <div className="h-1 w-full overflow-hidden rounded-full bg-line">
                <div className="h-full rounded-full bg-accent" style={{ width: `${percent}%` }} />
              </div>
              <p className="text-meta mt-1" role="status">
                {state === 'waiting' ? tAssets('upload.waitingForConnection') : state === 'checking' ? t('comparing') : t('checkingIn')}
              </p>
            </div>
          )}
          <FormError message={fileError ?? error} />
        </div>
      </Modal>
    </FileDropArea>
  )
}
