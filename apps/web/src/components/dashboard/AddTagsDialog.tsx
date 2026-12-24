'use client'

import { useState } from 'react'
import { useTranslations } from 'next-intl'

import TagAutocompleteInput from '@/components/shared/TagAutocompleteInput'
import { Button } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'

interface AddTagsDialogProps {
  /** How many assets get the tags. */
  count: number
  onCancel: () => void
  /** Adds the tags; the dialog closes when it resolves. */
  onAdd: (tags: string[]) => Promise<void>
}

/** Chooses tags to add to every selected asset. Tags the assets already have stay. */
export default function AddTagsDialog({ count, onCancel, onAdd }: AddTagsDialogProps) {
  const t = useTranslations('assets.grid.selection')
  const tAssets = useTranslations('assets')
  const tCommon = useTranslations('common')
  const [tags, setTags] = useState<string[]>([])
  const [adding, setAdding] = useState(false)

  const add = async () => {
    setAdding(true)
    try {
      await onAdd(tags)
    } finally {
      setAdding(false)
    }
  }

  return (
    <Modal
      title={t('addTagsTitle', { count })}
      size="sm"
      onClose={onCancel}
      dismissable={!adding}
      footer={
        <>
          <Button variant="secondary" onClick={onCancel} disabled={adding}>
            {tCommon('cancel')}
          </Button>
          <Button onClick={add} disabled={adding || tags.length === 0}>
            {adding ? t('addingTags') : t('addTags')}
          </Button>
        </>
      }
    >
      <TagAutocompleteInput
        tags={tags}
        onTagsChange={setTags}
        label={t('tagsLabel')}
        hint={t('addTagsHint')}
        addButtonLabel={tAssets('upload.addTag')}
      />
    </Modal>
  )
}
