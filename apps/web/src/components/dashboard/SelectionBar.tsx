'use client'

import { useTranslations } from 'next-intl'
import { ArrowDownTrayIcon, ArrowsRightLeftIcon, TagIcon, TrashIcon } from '@heroicons/react/24/outline'

import { Button } from '@/components/ui/Button'

interface SelectionBarProps {
  count: number
  total: number
  onSelectAll: () => void
  onClear: () => void
  onDownload: () => void
  /** Only when exactly two images are selected. */
  onCompare?: () => void
  /** Omitted when the user may not tag. */
  onAddTags?: () => void
  /** Omitted when the user may delete none of the selected assets. */
  onDelete?: () => void
  /** An action is running: its buttons wait. */
  busy?: boolean
  /** Touch devices: stops selecting. */
  onDone?: () => void
}

/** Shown above the library while assets are selected: the count and what can be done with them. */
export default function SelectionBar({ count, total, onSelectAll, onClear, onDownload, onCompare, onAddTags, onDelete, busy, onDone }: SelectionBarProps) {
  const t = useTranslations('assets.grid.selection')
  const tGrid = useTranslations('assets.grid')
  return (
    <div
      role="toolbar"
      aria-label={t('label')}
      className="flex w-full flex-wrap items-center justify-between gap-x-4 gap-y-2 rounded-card border border-line bg-raised py-1.5 pr-1.5 pl-4 shadow-overlay"
      onClick={(e) => e.stopPropagation()}
    >
      <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
        <span className="text-sm font-medium text-fg">{t('count', { count })}</span>
        {count < total && (
          <Button variant="ghost" size="sm" onClick={onSelectAll}>
            {t('selectAll')}
          </Button>
        )}
        <Button variant="ghost" size="sm" onClick={onClear}>
          {t('clear')}
        </Button>
      </div>
      <div className="flex flex-wrap gap-2">
        {onCompare && (
          <Button variant="secondary" size="sm" onClick={onCompare} disabled={busy}>
            <ArrowsRightLeftIcon className="h-4 w-4" aria-hidden />
            {t('compare')}
          </Button>
        )}
        <Button variant="secondary" size="sm" onClick={onDownload} disabled={busy}>
          <ArrowDownTrayIcon className="h-4 w-4" aria-hidden />
          {t('download')}
        </Button>
        {onAddTags && (
          <Button variant="secondary" size="sm" onClick={onAddTags} disabled={busy}>
            <TagIcon className="h-4 w-4" aria-hidden />
            {t('addTags')}
          </Button>
        )}
        {onDelete && (
          <Button variant="danger" size="sm" onClick={onDelete} disabled={busy}>
            <TrashIcon className="h-4 w-4" aria-hidden />
            {t('delete')}
          </Button>
        )}
        {onDone && (
          <Button variant="ghost" size="sm" onClick={onDone}>
            {tGrid('doneSelecting')}
          </Button>
        )}
      </div>
    </div>
  )
}
