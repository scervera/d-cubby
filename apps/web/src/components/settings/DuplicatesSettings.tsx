'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import { useLocale, useTranslations } from 'next-intl'
import { DocumentDuplicateIcon } from '@heroicons/react/24/outline'

import { getFileIcon } from '@/components/dashboard/assetUtils'
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import LibraryAsset from '@/components/shared/LibraryAsset'
import Pagination from '@/components/shared/Pagination'
import Badge from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import { EmptyState, Panel, Stat } from '@/components/ui/Panel'
import { LoadingBlock } from '@/components/ui/Spinner'
import { apiErrorMessage } from '@/lib/api'
import { apiErrorCode, personName } from '@/lib/documentVersions'
import {
  loadDuplicates,
  mergeAllDuplicates,
  mergeDuplicates,
  refusalOf,
  type DuplicateAsset,
  type DuplicateGroup,
  type DuplicatesPage,
  type MergeProgress,
} from '@/lib/duplicates'
import { formatBytes } from '@/lib/format'
import { toast } from '@/lib/toast'

/** Files the library has more than once, and merging them: one group, or all that can be. */
export default function DuplicatesSettings() {
  const t = useTranslations('settings.duplicates')
  const tCommon = useTranslations('common')
  const [page, setPage] = useState(1)
  const [data, setData] = useState<DuplicatesPage | null>(null)
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [asking, setAsking] = useState<DuplicateGroup | 'all' | null>(null)
  const [merging, setMerging] = useState(false)
  const [progress, setProgress] = useState<MergeProgress | null>(null)
  const [openId, setOpenId] = useState<number | null>(null)
  const left = useRef(false)
  const latest = useRef(0)

  const load = useCallback(async () => {
    const request = ++latest.current
    setLoading(true)
    try {
      const loaded = await loadDuplicates(page)
      if (request !== latest.current) return
      setLoadError(null)
      // Merging can empty the last page.
      if (loaded.groups.length === 0 && page > 1) setPage(Math.max(1, Math.min(page - 1, loaded.total_pages)))
      else setData(loaded)
    } catch (error) {
      if (request === latest.current) setLoadError(apiErrorMessage(error, t('loadFailed')))
    } finally {
      if (request === latest.current) setLoading(false)
    }
  }, [page, t])

  useEffect(() => {
    load()
  }, [load])

  // Leaving the page ends "merge all" after the batch that is running.
  useEffect(() => {
    left.current = false
    return () => {
      left.current = true
    }
  }, [])

  const merge = async () => {
    if (!asking) return
    setMerging(true)
    try {
      if (asking === 'all') {
        setProgress({ groups: 0, copies: 0, skipped: 0 })
        const done = await mergeAllDuplicates((soFar) => {
          setProgress(soFar)
          return !left.current
        })
        toast.success([t('mergedAll', { groups: done.groups, copies: done.copies }), done.skipped > 0 && t('skipped', { count: done.skipped })].filter(Boolean).join(' '))
      } else {
        const { copies } = await mergeDuplicates(asking.key)
        toast.success(t('merged', { count: copies }))
      }
    } catch (error) {
      const refusal = refusalOf(apiErrorCode(error))
      toast.error(refusal ? t(`refusals.${refusal}`) : apiErrorMessage(error, t('mergeFailed')))
    } finally {
      setMerging(false)
      setProgress(null)
      setAsking(null)
      if (!left.current) load()
    }
  }

  if (loadError && !data) {
    return (
      <div className="space-y-3">
        <p className="text-sm text-danger-text">{loadError}</p>
        <Button variant="secondary" onClick={load} loading={loading}>
          {t('tryAgain')}
        </Button>
      </div>
    )
  }
  if (!data) return <LoadingBlock label={t('loading')} />
  if (data.groups.length === 0) return <EmptyState icon={<DocumentDuplicateIcon />} title={t('emptyTitle')} description={t('emptyBody')} />

  const { totals, retention_days: days } = data
  const all = asking === 'all'
  const dialogBody = asking && [all ? t('confirmAll', { groups: totals.mergeable_groups, copies: totals.mergeable_copies }) : t('confirmOne', { count: asking.count - 1 }), t('space', { days })]

  return (
    <>
      <Panel>
        <div className="flex flex-wrap items-center justify-between gap-x-8 gap-y-4">
          <div className="flex flex-wrap gap-x-8 gap-y-3">
            <Stat label={t('stats.groups')} value={totals.groups.toLocaleString()} />
            <Stat label={t('stats.copies')} value={totals.copies.toLocaleString()} />
            <Stat label={t('stats.space')} value={formatBytes(totals.bytes)} />
          </div>
          {totals.mergeable_groups > 0 && (
            <Button onClick={() => setAsking('all')} disabled={merging}>
              {t('mergeAll')}
            </Button>
          )}
        </div>
        <p className="mt-4 max-w-prose text-sm text-muted">{t('explanation', { days })}</p>
      </Panel>

      {loadError && <p className="text-sm text-danger-text">{loadError}</p>}

      <ul className="space-y-4" aria-busy={loading}>
        {data.groups.map((group) => (
          <li key={group.key}>
            <Group group={group} disabled={merging || loading} onMerge={() => setAsking(group)} onOpen={setOpenId} />
          </li>
        ))}
      </ul>

      {data.total_pages > 1 && (
        <Pagination
          currentPage={data.page}
          totalPages={data.total_pages}
          totalItems={totals.groups}
          itemsPerPage={data.per_page}
          onPageChange={setPage}
          loading={loading || merging}
        />
      )}

      <ConfirmDialog
        open={asking !== null}
        title={all ? t('mergeAll') : t('confirmTitle')}
        body={progress ? t('progress', { done: progress.groups, total: Math.max(totals.mergeable_groups, progress.groups) }) : (dialogBody || []).join('\n\n')}
        cancelLabel={tCommon('cancel')}
        confirmLabel={t('merge')}
        danger={false}
        loading={merging}
        onCancel={() => setAsking(null)}
        onConfirm={merge}
      />
      {openId !== null && (
        <LibraryAsset
          assetId={openId}
          onClose={() => {
            setOpenId(null)
            load()
          }}
        />
      )}
    </>
  )
}

function Group({ group, disabled, onMerge, onOpen }: { group: DuplicateGroup; disabled: boolean; onMerge: () => void; onOpen: (id: number) => void }) {
  const t = useTranslations('settings.duplicates')
  const refusal = refusalOf(group.blocked)
  const more = group.count - group.assets.length
  return (
    <Panel
      title={t('group', { count: group.count, size: formatBytes(group.byte_size) })}
      description={refusal ? t(`refusals.${refusal}`) : t('groupExtra', { size: formatBytes(group.extra_bytes) })}
      actions={
        group.blocked ? (
          <Badge tone="warning">{t('blocked')}</Badge>
        ) : (
          <Button variant="secondary" size="sm" onClick={onMerge} disabled={disabled} aria-label={t('mergeGroup', { name: group.assets[0]?.name ?? '' })}>
            {t('merge')}
          </Button>
        )
      }
      padded={false}
    >
      <ul className="divide-y divide-line">
        {group.assets.map((asset) => (
          <Copy key={asset.id} asset={asset} kept={!group.blocked && asset.id === group.keep_id} onOpen={() => onOpen(asset.id)} />
        ))}
      </ul>
      {more > 0 && <p className="border-t px-4 py-3 text-sm text-muted">{t('more', { count: more })}</p>}
    </Panel>
  )
}

function Copy({ asset, kept, onOpen }: { asset: DuplicateAsset; kept: boolean; onOpen: () => void }) {
  const t = useTranslations('settings.duplicates')
  const locale = useLocale()
  const thumb = asset.thumbnail_url || asset.preview_url
  const Icon = getFileIcon(asset.file_type)
  const added = new Date(asset.created_at).toLocaleDateString(locale, { dateStyle: 'medium' })
  const person = personName(asset.user)
  return (
    <li className="flex items-center gap-3 px-4 py-3">
      <div className="thumb-shadow thumb-shadow-small h-10 w-10 shrink-0 rounded-thumb bg-sunken">
        {thumb ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={thumb} alt="" className="h-full w-full rounded-thumb object-cover" />
        ) : (
          <div className="flex h-full w-full items-center justify-center">
            <Icon className="h-5 w-5 text-subtle" />
          </div>
        )}
      </div>
      <div className="min-w-0 flex-1">
        <button type="button" onClick={onOpen} className="block max-w-full truncate text-left text-sm font-medium text-fg underline-offset-3 hover:underline">
          {asset.name}
        </button>
        <p className="text-meta">{person ? t('addedBy', { date: added, name: person }) : t('added', { date: added })}</p>
        {!!asset.tags?.length && (
          <div className="mt-1.5 flex flex-wrap gap-1">
            {asset.tags.map((tag) => (
              <Badge key={tag.id}>{tag.name}</Badge>
            ))}
          </div>
        )}
      </div>
      {kept && <Badge tone="accent" className="shrink-0">{t('kept')}</Badge>}
    </li>
  )
}
