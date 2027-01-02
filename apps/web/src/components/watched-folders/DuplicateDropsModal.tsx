'use client'

import { useCallback, useEffect, useState } from 'react'
import { useTranslations } from 'next-intl'

import LibraryAsset from '@/components/shared/LibraryAsset'
import { Button } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import { LoadingBlock } from '@/components/ui/Spinner'
import { watchedFolderErrors, watchedFoldersApi, type DuplicateDrops } from '@/lib/watchedFoldersApi'

/** The signed-in user's network drops that weren't added because the library already had the file. */
export default function DuplicateDropsModal({ onClose, onChanged }: { onClose: () => void; onChanged: () => void }) {
  const t = useTranslations('watchedFolders.duplicateDrops')
  const tCommon = useTranslations('common')
  const [drops, setDrops] = useState<DuplicateDrops | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [clearing, setClearing] = useState(false)
  const [openId, setOpenId] = useState<number | null>(null)

  const load = useCallback(async () => {
    try {
      const loaded = await watchedFoldersApi.duplicateDrops()
      setDrops(loaded)
      setError(null)
      return loaded
    } catch (err) {
      setError(watchedFolderErrors(err, t('loadFailed')))
      return null
    }
  }, [t])

  useEffect(() => {
    load()
  }, [load])

  const clear = async () => {
    if (!drops) return
    setClearing(true)
    try {
      await watchedFoldersApi.clearDuplicateDrops(drops.items.map((drop) => drop.id))
      onChanged()
      // More than one list's worth, or some that arrived meanwhile: show those.
      const left = await load()
      if (left?.total === 0) onClose()
    } catch (err) {
      setError(watchedFolderErrors(err, t('clearFailed')))
    } finally {
      setClearing(false)
    }
  }

  if (openId !== null) {
    return (
      <LibraryAsset
        assetId={openId}
        onClose={() => {
          setOpenId(null)
          // It may have been deleted there.
          load()
          onChanged()
        }}
      />
    )
  }

  return (
    <Modal
      title={t('title')}
      onClose={onClose}
      size="lg"
      footer={
        <>
          {drops && drops.items.length > 0 && (
            <Button variant="secondary" onClick={clear} disabled={clearing}>
              {t('clear')}
            </Button>
          )}
          <Button onClick={onClose}>{tCommon('close')}</Button>
        </>
      }
    >
      <p className="mb-4 text-sm text-muted">{t('intro')}</p>
      {error && <p className="mb-4 text-sm text-danger-text" role="alert">{error}</p>}
      {drops === null ? (
        !error && <LoadingBlock />
      ) : drops.items.length === 0 ? (
        <p className="py-6 text-center text-sm text-subtle">{t('empty')}</p>
      ) : (
        <ul className="divide-y">
          {drops.items.map((drop) => (
            <li key={drop.id} className="flex items-center gap-3 py-3">
              <div className="min-w-0 flex-1">
                <p className="text-sm font-medium break-all text-fg">{drop.name}</p>
                <p className="text-sm break-all text-muted">{t('inLibraryAs', { name: drop.asset_name })}</p>
                <p className="text-meta">{new Date(drop.dropped_at).toLocaleString()}</p>
              </div>
              <Button variant="secondary" size="sm" onClick={() => setOpenId(drop.asset_id)} aria-label={t('openNamed', { name: drop.asset_name })}>
                {t('open')}
              </Button>
            </li>
          ))}
        </ul>
      )}
    </Modal>
  )
}
