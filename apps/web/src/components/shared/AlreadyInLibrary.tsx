'use client'

import { useState } from 'react'
import { useTranslations } from 'next-intl'

import LibraryAsset from '@/components/shared/LibraryAsset'
import { Button } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import type { DuplicateFile } from '@/lib/uploads'

/** After an upload: the files that weren't stored again, each with a link to the asset that has it. */
export default function AlreadyInLibrary({ files, onClose }: { files: DuplicateFile[]; onClose: () => void }) {
  const t = useTranslations('assets')
  const tCommon = useTranslations('common')
  const [openId, setOpenId] = useState<number | null>(null)

  if (files.length === 0) return null
  if (openId !== null) return <LibraryAsset assetId={openId} onClose={() => setOpenId(null)} />

  return (
    <Modal title={t('upload.alreadyInLibrary.title')} onClose={onClose} footer={<Button onClick={onClose}>{tCommon('close')}</Button>}>
      <p className="mb-4 text-sm text-muted">{t('upload.alreadyInLibrary.body', { count: files.length })}</p>
      <ul className="max-h-72 space-y-2 overflow-y-auto">
        {files.map((file, index) => (
          <li key={index} className="flex items-center gap-3 rounded-control bg-sunken p-2.5">
            <p className="min-w-0 flex-1 truncate text-sm text-fg" title={file.name}>
              {file.name}
            </p>
            <Button variant="secondary" size="sm" onClick={() => setOpenId(file.assetId)} aria-label={t('upload.alreadyInLibrary.openFile', { name: file.name })}>
              {t('upload.alreadyInLibrary.open')}
            </Button>
          </li>
        ))}
      </ul>
    </Modal>
  )
}
