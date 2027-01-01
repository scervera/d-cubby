'use client'

import { useCallback, useEffect, useState } from 'react'
import { useTranslations } from 'next-intl'
import { ExclamationCircleIcon, TrashIcon } from '@heroicons/react/24/outline'

import { formatFileSize } from '@/components/dashboard/assetUtils'
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import { IconButton } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import { LoadingBlock } from '@/components/ui/Spinner'
import { quarantineAdvice, watchedFolderErrors, watchedFoldersApi, type QuarantinedDrop, type WatchedFolder } from '@/lib/watchedFoldersApi'

/** Network drops that couldn't be imported: everyone's in a folder, or without one the signed-in user's own. */
export default function QuarantineModal({
  folder,
  onClose,
  onChanged,
}: {
  folder?: WatchedFolder
  onClose: () => void
  /** Something was deleted. */
  onChanged: () => void
}) {
  const t = useTranslations('watchedFolders.quarantine')
  const tCommon = useTranslations('common')
  const [drops, setDrops] = useState<QuarantinedDrop[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [deletingDrop, setDeletingDrop] = useState<QuarantinedDrop | null>(null)
  const [deleting, setDeleting] = useState(false)
  const [deleteError, setDeleteError] = useState<string | null>(null)
  const folderId = folder?.id

  const load = useCallback(async () => {
    try {
      setDrops(await watchedFoldersApi.quarantined(folderId))
      setError(null)
    } catch (err) {
      setError(watchedFolderErrors(err, t('loadFailed')))
    }
  }, [folderId, t])

  useEffect(() => {
    load()
  }, [load])

  const askToDelete = (drop: QuarantinedDrop | null) => {
    setDeleteError(null)
    setDeletingDrop(drop)
  }

  const handleDelete = async () => {
    if (!deletingDrop) return
    setDeleting(true)
    try {
      await watchedFoldersApi.deleteQuarantined(deletingDrop.id, folderId)
      askToDelete(null)
      onChanged()
      await load()
    } catch (err) {
      setDeleteError(watchedFolderErrors(err, t('deleteFailed')))
    } finally {
      setDeleting(false)
    }
  }

  return (
    <Modal title={folder ? `${t('title')} — ${folder.name}` : t('title')} onClose={onClose} size="lg">
      <p className="mb-4 text-sm text-muted">{folder ? t('introAdmin') : t('intro')}</p>
      {error ? (
        <p className="text-sm text-danger-text">{error}</p>
      ) : drops === null ? (
        <LoadingBlock />
      ) : drops.length === 0 ? (
        <p className="py-6 text-center text-sm text-subtle">{t('empty')}</p>
      ) : (
        <ul className="divide-y">
          {drops.map((drop) => (
            <li key={drop.id} className="flex items-start gap-3 py-3">
              <ExclamationCircleIcon className="mt-0.5 h-5 w-5 shrink-0 text-danger-text" aria-hidden />
              <div className="min-w-0 flex-1">
                <p className="text-sm font-medium break-all text-danger-text">{drop.name}</p>
                <p className="text-meta">
                  {[
                    formatFileSize(drop.size),
                    new Date(drop.dropped_at).toLocaleString(),
                    folder ? drop.dropped_by?.name || drop.dropped_by?.email || t('unknownUser') : drop.watched_folder.name,
                  ].join(' · ')}
                </p>
                <p className="mt-1 text-sm text-muted">{t(`advice.${quarantineAdvice(drop)}`)}</p>
              </div>
              <IconButton
                size="sm"
                variant="danger-ghost"
                onClick={() => askToDelete(drop)}
                title={t('delete')}
                aria-label={t('deleteNamed', { name: drop.name })}
              >
                <TrashIcon className="h-4 w-4" aria-hidden />
              </IconButton>
            </li>
          ))}
        </ul>
      )}
      <ConfirmDialog
        open={!!deletingDrop}
        title={t('delete')}
        body={t('confirmDelete', { name: deletingDrop?.name ?? '' })}
        cancelLabel={tCommon('cancel')}
        confirmLabel={t('delete')}
        loading={deleting}
        error={deleteError}
        onCancel={() => askToDelete(null)}
        onConfirm={handleDelete}
      />
    </Modal>
  )
}
