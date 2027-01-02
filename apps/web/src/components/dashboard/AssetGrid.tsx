'use client'

import { useCallback, useEffect, useRef, useState, type DragEvent, type MouseEvent, type TouchEvent } from 'react'
import { useTranslations } from 'next-intl'
import { ArrowDownTrayIcon, EllipsisHorizontalIcon, EyeIcon, PhotoIcon, TrashIcon } from '@heroicons/react/24/outline'
import { CheckIcon, LockClosedIcon, PlayIcon } from '@heroicons/react/20/solid'

import ConfirmDialog from '@/components/shared/ConfirmDialog'
import AudioThumbnail from '@/components/ui/AudioThumbnail'
import Badge from '@/components/ui/Badge'
import { Button, buttonClass } from '@/components/ui/Button'
import { Menu, MenuItem } from '@/components/ui/Menu'
import { EmptyState } from '@/components/ui/Panel'
import { sizeConfig } from '@/components/ui/ThumbnailSizeSelector'
import { useThumbnailSize } from '@/contexts/ThumbnailSizeContext'
import type { User } from '@/hooks/useAuth'
import { useDownloadSettings } from '@/hooks/useDownloadSettings'
import { useIsTouchDevice } from '@/hooks/useIsTouchDevice'
import { api, apiErrorMessage } from '@/lib/api'
import { canWrite } from '@/lib/auth/permissions'
import { canRestoreAsset } from '@/lib/auth/permissions'
import { pause, runLimited } from '@/lib/runLimited'
import { API_ENDPOINTS } from '@/lib/config'
import type { Asset } from '@/lib/dam/types'
import { apiErrorCode, isCheckedOut, isCheckedOutBy, personName } from '@/lib/documentVersions'
import { clickSelection, emptySelection, pruneSelection, selectAll, toggleSelection, type Selection } from '@/lib/selection'
import toast from '@/lib/toast'

import AddTagsDialog from './AddTagsDialog'
import AssetDetailModal from './AssetDetailModal'
import CompareView from './CompareView'
import SelectionBar from './SelectionBar'
import { downloadUrlDragData, fileTypeLabel, formatDate, formatFileSize, getAssetTags, getFileIcon, isAudio, isImage, isVideo, tagName } from './assetUtils'

/** How long a touch must last to start selecting. */
const LONG_PRESS_MS = 500

/** Whether a key press belongs to a text field rather than the library. */
const isTyping = (target: EventTarget | null) =>
  target instanceof HTMLElement && (target.isContentEditable || ['INPUT', 'TEXTAREA', 'SELECT'].includes(target.tagName))

interface AssetGridProps {
  assets: Asset[]
  /** Current library category ("all", "image", ... or "smart_folder_<id>"); used for headings. */
  category: string
  viewMode?: 'grid' | 'list'
  onAssetsChange?: () => void
  user?: User | null
  /** Picker mode: clicking an asset calls onSelectAsset instead of opening details. */
  selectionMode?: boolean
  onSelectAsset?: (asset: Asset) => void
  /** Hide the per-asset menu (download/delete). */
  hideActions?: boolean
  selectedAssetIds?: Set<string> | string[]
}

type PendingDelete = { kind: 'single'; asset: Asset; resolve: (deleted: boolean) => void } | { kind: 'selection' }

/** Requests at a time for the selection's actions. */
const ACTION_CONCURRENCY = 4
/** Browsers block downloads started too close together. */
const DOWNLOAD_GAP_MS = 400
const MULTI_DOWNLOAD_HINT_KEY = 'dcubby.multiDownloadHintShown'

export default function AssetGrid({
  assets,
  category,
  viewMode = 'grid',
  onAssetsChange,
  user,
  selectionMode = false,
  onSelectAsset,
  hideActions = false,
  selectedAssetIds,
}: AssetGridProps) {
  const tAssets = useTranslations('assets')
  const tCommon = useTranslations('common')
  const { downloadAsset } = useDownloadSettings()
  const isTouchDevice = useIsTouchDevice()
  const { thumbnailSize } = useThumbnailSize()
  const size = sizeConfig[thumbnailSize || 'medium']

  const [selectedAsset, setSelectedAsset] = useState<Asset | null>(null)
  const [deletingId, setDeletingId] = useState<string | null>(null)
  const [pendingDelete, setPendingDelete] = useState<PendingDelete | null>(null)
  // An action on the selection is running (download, tags, delete).
  const [selectionBusy, setSelectionBusy] = useState(false)
  const [addingTags, setAddingTags] = useState(false)
  const [comparing, setComparing] = useState(false)
  const [failedThumbnailIds, setFailedThumbnailIds] = useState<Set<string>>(new Set())
  // The library's own selection (not picker mode). On touch devices a tap
  // opens an asset unless "selecting" is on (the Select button, or a long press).
  const [selection, setSelection] = useState<Selection>(emptySelection)
  const [selecting, setSelecting] = useState(false)
  const longPress = useRef<{ timer: ReturnType<typeof setTimeout> | null; fired: boolean }>({ timer: null, fired: false })

  const safeAssets = Array.isArray(assets) ? assets : []
  const showMenu = !selectionMode && !hideActions
  const librarySelectable = !selectionMode
  const order = safeAssets.map((a) => String(a.id))

  // Retry failed thumbnails after the list changes (page, search, upload); keep only the
  // selected assets still shown (another page, filter or search empties the selection).
  const assetKey = order.join(',')
  useEffect(() => {
    setFailedThumbnailIds(new Set())
    setSelection((current) => pruneSelection(current, assetKey ? assetKey.split(',') : []))
  }, [assetKey])

  const handleThumbnailError = useCallback((assetId: string) => {
    setFailedThumbnailIds((prev) => (prev.has(assetId) ? prev : new Set(prev).add(assetId)))
  }, [])

  // Cmd/Ctrl-A selects the page and Esc clears, unless a dialog or a text field has the keys.
  const keysActive = librarySelectable && !selectedAsset && !pendingDelete && !addingTags && !comparing
  useEffect(() => {
    if (!keysActive) return
    const onKeyDown = (e: KeyboardEvent) => {
      if (isTyping(e.target) || document.querySelector('[role="dialog"], dialog[open]')) return
      if ((e.metaKey || e.ctrlKey) && !e.altKey && !e.shiftKey && e.key.toLowerCase() === 'a') {
        e.preventDefault()
        setSelection(selectAll(assetKey ? assetKey.split(',') : []))
      } else if (e.key === 'Escape') {
        setSelection(emptySelection())
        setSelecting(false)
      }
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [keysActive, assetKey])

  const isLibrarySelected = (asset: Asset) => librarySelectable && selection.ids.has(String(asset.id))
  const toggleLibrarySelection = (asset: Asset) => setSelection((current) => toggleSelection(current, String(asset.id)))

  const isSelected = (asset: Asset) => {
    if (!selectedAssetIds) return false
    const id = String(asset.id)
    return Array.isArray(selectedAssetIds) ? selectedAssetIds.includes(id) : selectedAssetIds.has(id)
  }

  // Assets this user may delete (admins: all; editors: their own uploads).
  const deletable = (asset: Asset) => canRestoreAsset(user, { user_id: asset.attributes.user_id })

  const deleteAsset = async (asset: Asset) => {
    setDeletingId(asset.id)
    try {
      await api.delete(API_ENDPOINTS.ASSETS.DELETE(asset.id))
      onAssetsChange?.()
      return true
    } catch (error) {
      toast.error(apiErrorCode(error) === 'checked_out' ? tAssets('versions.deleteRefused') : apiErrorMessage(error, tAssets('grid.deleteFailed')))
      return false
    } finally {
      setDeletingId(null)
    }
  }

  /** Asks for confirmation, then moves the asset to the recycle bin. */
  const requestDelete = (asset: Asset) =>
    new Promise<boolean>((resolve) => {
      if (isCheckedOut(asset)) {
        toast.error(tAssets('versions.deleteRefused'))
        return resolve(false)
      }
      setPendingDelete({ kind: 'single', asset, resolve })
    })

  const selectedAssets = librarySelectable ? safeAssets.filter((a) => selection.ids.has(String(a.id))) : []
  // A document someone has checked out can't be deleted, by anyone.
  const deletableSelected = selectedAssets.filter((asset) => deletable(asset) && !isCheckedOut(asset))
  const skippedCheckedOut = selectedAssets.filter((asset) => deletable(asset) && isCheckedOut(asset)).length
  const skippedOthers = selectedAssets.length - deletableSelected.length - skippedCheckedOut
  // Compare takes exactly two images.
  const comparePair = selectedAssets.length === 2 && selectedAssets.every(isImage) ? (selectedAssets as [Asset, Asset]) : null
  // One of the two was deleted or unselected (from its details): close the compare view.
  const hasPair = comparePair !== null
  useEffect(() => {
    if (comparing && !hasPair) setComparing(false)
  }, [comparing, hasPair])

  /** Moves the selected assets this user may delete to the recycle bin; the others stay. */
  const deleteSelected = async () => {
    setSelectionBusy(true)
    const { ok, failed } = await runLimited(deletableSelected, ACTION_CONCURRENCY, (asset) => api.delete(API_ENDPOINTS.ASSETS.DELETE(asset.id)))
    setSelectionBusy(false)
    if (ok.length > 0) toast.success(tAssets('grid.bulk.deletedSuccess', { count: ok.length }))
    if (failed.length > 0) toast.error(tAssets('grid.bulk.deleteFailed'))
    // What couldn't be deleted stays selected, to try again.
    setSelection((current) => ({ ids: new Set(failed.map((a) => String(a.id))), anchor: current.anchor }))
    onAssetsChange?.()
  }

  /** Downloads each selected original as its own file, one after another. */
  const downloadSelected = async () => {
    setSelectionBusy(true)
    let failed = 0
    for (const [index, asset] of selectedAssets.entries()) {
      if (index > 0) await pause(DOWNLOAD_GAP_MS)
      if (!(await handleDownload(asset, { quiet: true }))) failed += 1
    }
    setSelectionBusy(false)
    if (failed > 0) toast.error(tAssets('grid.selection.downloadFailed', { count: failed }))
    // Browsers hold back every download after the first until the site is allowed to download
    // several files, and the page can't tell. Say so once a session.
    if (selectedAssets.length - failed > 1 && !sessionStorage.getItem(MULTI_DOWNLOAD_HINT_KEY)) {
      sessionStorage.setItem(MULTI_DOWNLOAD_HINT_KEY, '1')
      toast.info(tAssets('grid.selection.multipleDownloadsHint'), { duration: 12000 })
    }
  }

  /** Adds each tag to each selected asset (tags an asset already has stay as they are). */
  const addTagsToSelected = async (tags: string[]) => {
    const assetsToTag = selectedAssets
    const { failed } = await runLimited(assetsToTag, ACTION_CONCURRENCY, async (asset) => {
      for (const tag of tags) await api.post(API_ENDPOINTS.ASSETS.ADD_TAG(asset.id), { tag_name: tag })
    })
    setAddingTags(false)
    const tagged = assetsToTag.length - failed.length
    if (tagged > 0) toast.success(tAssets('grid.selection.tagsAdded', { tags: tags.length, count: tagged }))
    if (failed.length > 0) toast.error(tAssets('grid.selection.tagsFailed', { count: failed.length }))
    onAssetsChange?.()
  }

  /** Downloads one original; returns whether it worked. Quiet: the caller reports failures. */
  const handleDownload = async (asset: Asset, { quiet = false } = {}) => {
    try {
      const started = await downloadAsset(asset)
      if (!started && !quiet) toast.error(tAssets('download.noUrl'))
      return started
    } catch (error) {
      if (!quiet) toast.error(tAssets('download.failedWithError', { error: error instanceof Error ? error.message : tAssets('download.unknownError') }))
      return false
    }
  }

  /** Chromium browsers download the original when a thumbnail is dropped on the desktop or a folder. */
  const canDragOut = !selectionMode
  const onThumbnailDragStart = (e: DragEvent, asset: Asset) => {
    const data = downloadUrlDragData(asset, window.location.origin)
    if (!data) {
      e.preventDefault()
      return
    }
    e.dataTransfer.effectAllowed = 'copy'
    e.dataTransfer.setData('DownloadURL', data)
  }

  /**
   * Card click: picker mode picks. In the library a click selects (Cmd/Ctrl
   * adds or removes, Shift selects a range) and a double-click opens; on touch devices a tap
   * opens, or toggles while selecting.
   */
  const onThumbnailClick = (e: MouseEvent, asset: Asset) => {
    e.preventDefault()
    e.stopPropagation()
    if (longPress.current.fired) {
      longPress.current.fired = false
      return
    }
    if (selectionMode) onSelectAsset?.(asset)
    else if (isTouchDevice) {
      if (selecting) toggleLibrarySelection(asset)
      else setSelectedAsset(asset)
    } else {
      setSelection((current) => clickSelection(current, order, String(asset.id), { toggle: e.metaKey || e.ctrlKey, range: e.shiftKey }))
    }
  }

  // Shift-click would otherwise select the text between the click and the last one.
  const onThumbnailMouseDown = (e: MouseEvent) => {
    if (e.shiftKey) e.preventDefault()
  }

  // A long press starts selecting, with the pressed asset selected.
  const cancelLongPress = () => {
    if (longPress.current.timer) clearTimeout(longPress.current.timer)
    longPress.current.timer = null
  }
  const onThumbnailTouchStart = (_e: TouchEvent, asset: Asset) => {
    if (!librarySelectable) return
    cancelLongPress()
    longPress.current.fired = false
    longPress.current.timer = setTimeout(() => {
      longPress.current.timer = null
      longPress.current.fired = true
      setSelecting(true)
      setSelection((current) => (current.ids.has(String(asset.id)) ? current : toggleSelection(current, String(asset.id))))
    }, LONG_PRESS_MS)
  }

  /** A click on the space between assets clears the selection, as in Finder. */
  const onBackgroundClick = (e: MouseEvent) => {
    if (e.target === e.currentTarget && librarySelectable && !isTouchDevice) setSelection(emptySelection())
  }

  /** Handlers shared by grid and list thumbnails. */
  const thumbnailHandlers = (asset: Asset) => ({
    onClick: (e: MouseEvent) => onThumbnailClick(e, asset),
    onDoubleClick: (e: MouseEvent) => onThumbnailDoubleClick(e, asset),
    onMouseDown: onThumbnailMouseDown,
    onTouchStart: (e: TouchEvent) => onThumbnailTouchStart(e, asset),
    onTouchMove: cancelLongPress,
    onTouchEnd: cancelLongPress,
    onTouchCancel: cancelLongPress,
    onContextMenu: (e: MouseEvent) => {
      if (isTouchDevice && librarySelectable) e.preventDefault()
    },
    draggable: canDragOut && Boolean(asset.attributes.file_url),
    onDragStart: (e: DragEvent) => onThumbnailDragStart(e, asset),
  })

  const onThumbnailDoubleClick = (e: MouseEvent, asset: Asset) => {
    e.preventDefault()
    if (selectionMode || isTouchDevice) return
    setSelectedAsset(asset)
  }

  const categoryLabel = (() => {
    switch (category) {
      case 'image':
        return tAssets('filters.categories.images')
      case 'video':
        return tAssets('filters.categories.videos')
      case 'audio':
        return tAssets('filters.categories.audio')
      case 'document':
        return tAssets('filters.categories.documents')
      default:
        return ''
    }
  })()

  const confirmDialog = (
    <ConfirmDialog
      open={pendingDelete !== null}
      title={pendingDelete?.kind === 'selection' ? tAssets('grid.bulk.confirmTitle') : tAssets('grid.confirmDeleteTitle')}
      body={
        pendingDelete?.kind === 'selection'
          ? [
              tAssets('grid.bulk.confirmBulkDelete', { count: deletableSelected.length }),
              skippedOthers > 0 ? tAssets('grid.selection.deleteSkips', { count: skippedOthers }) : '',
              skippedCheckedOut > 0 ? tAssets('grid.selection.deleteSkipsCheckedOut', { count: skippedCheckedOut }) : '',
            ]
              .filter(Boolean)
              .join(' ')
          : tAssets('grid.confirmDeleteAsset')
      }
      confirmLabel={tAssets('details.actions.delete')}
      cancelLabel={tCommon('cancel')}
      loading={selectionBusy}
      onConfirm={async () => {
        const pending = pendingDelete
        setPendingDelete(null)
        if (pending?.kind === 'single') pending.resolve(await deleteAsset(pending.asset))
        else if (pending?.kind === 'selection') await deleteSelected()
      }}
      onCancel={() => {
        if (pendingDelete?.kind === 'single') pendingDelete.resolve(false)
        setPendingDelete(null)
      }}
    />
  )

  const detailModal = selectedAsset && (
    <AssetDetailModal
      key={selectedAsset.id}
      asset={selectedAsset}
      user={user}
      onClose={() => {
        setSelectedAsset(null)
        onAssetsChange?.()
      }}
      onAssetsChange={onAssetsChange}
      onDownload={handleDownload}
      onDelete={requestDelete}
      deletingAssetId={deletingId}
    />
  )

  if (safeAssets.length === 0) {
    return (
      <EmptyState
        icon={<PhotoIcon aria-hidden />}
        title={tAssets('grid.emptyTitle')}
        description={categoryLabel ? tAssets('grid.emptyCategoryHint', { category: categoryLabel }) : tAssets('grid.emptyAllHint')}
      />
    )
  }

  // Controls drawn over a thumbnail sit on a neutral scrim so they read on any image.
  const overlayChip = 'flex h-7 w-7 items-center justify-center rounded-control bg-scrim text-on-scrim'

  const renderMenu = (asset: Asset, buttonClassName: string) => (
    <Menu
      label={tAssets('grid.actionsMenu', { name: asset.attributes.name })}
      button={<EllipsisHorizontalIcon className="h-4 w-4" aria-hidden />}
      buttonClassName={buttonClassName}
    >
      <MenuItem icon={<EyeIcon aria-hidden />} onClick={() => setSelectedAsset(asset)}>
        {tAssets('details.actions.view')}
      </MenuItem>
      <MenuItem icon={<ArrowDownTrayIcon aria-hidden />} onClick={() => handleDownload(asset)}>
        {tAssets('details.actions.download')}
      </MenuItem>
      {deletable(asset) && (
        <MenuItem icon={<TrashIcon aria-hidden />} danger disabled={deletingId === asset.id} onClick={() => requestDelete(asset)}>
          {deletingId === asset.id ? tAssets('grid.bulk.deleting') : tAssets('details.actions.delete')}
        </MenuItem>
      )}
    </Menu>
  )

  /** Marked in picker mode when chosen, or selected in the library. */
  const isMarked = (asset: Asset) => (selectionMode ? isSelected(asset) : isLibrarySelected(asset))

  const renderMark = (asset: Asset, compact = false) => {
    if (selectionMode && isSelected(asset)) {
      return (
        <span className="absolute top-1.5 left-1.5 flex h-6 w-6 items-center justify-center rounded-control bg-accent text-on-accent">
          <CheckIcon className="h-4 w-4" aria-hidden />
        </span>
      )
    }
    if (librarySelectable) {
      const on = isLibrarySelected(asset)
      // Without hover (touch), the box shows only while selecting.
      if (isTouchDevice && !selecting && !on) return null
      const shown = on || selecting
      return (
        <button
          type="button"
          role="checkbox"
          aria-checked={on}
          aria-label={tAssets('grid.selectAsset', { name: asset.attributes.name })}
          onClick={(e) => {
            e.stopPropagation()
            toggleLibrarySelection(asset)
          }}
          onDoubleClick={(e) => e.stopPropagation()}
          className={`absolute flex items-center justify-center rounded-control transition-opacity duration-100 ${
            compact ? 'top-0.5 left-0.5 h-5 w-5' : 'top-1.5 left-1.5 h-6 w-6'
          } ${on ? 'bg-accent text-on-accent' : 'bg-scrim text-on-scrim'} ${shown ? '' : 'opacity-0 group-hover:opacity-100 focus-visible:opacity-100'}`}
        >
          {on ? <CheckIcon className={compact ? 'h-3.5 w-3.5' : 'h-4 w-4'} aria-hidden /> : <span className="h-3 w-3 rounded-[3px] border-2 border-current" aria-hidden />}
        </button>
      )
    }
    return null
  }

  /** A document's version number, from 2, and a lock while someone has it checked out. */
  const renderVersion = (asset: Asset, className: string) => {
    const { version = 1, versionable, checked_out_by } = asset.attributes
    const checkedOut = isCheckedOut(asset)
    if (!versionable || (version < 2 && !checkedOut)) return null
    const holder = isCheckedOutBy(asset, user)
      ? tAssets('versions.checkedOutByYou')
      : tAssets('versions.checkedOutBy', { name: personName(checked_out_by) || tAssets('versions.someone') })
    const label = [version > 1 ? tAssets('versions.number', { number: version }) : '', checkedOut ? holder : ''].filter(Boolean).join(' · ')
    return (
      <span className={`flex items-center gap-1 text-xs font-medium tabular-nums ${className}`} title={label}>
        <span className="sr-only">{label}</span>
        {version > 1 && <span aria-hidden>{tAssets('versions.short', { number: version })}</span>}
        {checkedOut && <LockClosedIcon className="h-3.5 w-3.5" aria-hidden />}
      </span>
    )
  }

  // The outline is offset so the accent never sits directly on the image.
  const markClass = (asset: Asset) => (isMarked(asset) ? 'outline-2 outline-offset-2 outline-accent' : '')

  const nameClass = (asset: Asset) => (isMarked(asset) ? 'rounded-thumb bg-accent px-1.5 text-on-accent' : 'text-fg')

  const renderTags = (asset: Asset) => {
    const tags = getAssetTags(asset)
    if (tags.length === 0) return null
    return (
      <div className="mt-1.5 flex flex-wrap gap-1">
        {tags.slice(0, 3).map((tag) => (
          <Badge key={String(tag.id)}>{tagName(tag) || tAssets('details.tags.unknownTag')}</Badge>
        ))}
        {tags.length > 3 && <Badge>+{tags.length - 3}</Badge>}
      </div>
    )
  }

  const renderThumbnailContent = (asset: Asset, audioSize: 'small' | 'medium' | 'large' | 'xlarge', iconSize: string, fit: string) => {
    const Icon = getFileIcon(asset.attributes.file_type)
    if (isAudio(asset)) return <AudioThumbnail className="absolute inset-0" size={audioSize} />
    if (asset.attributes.thumbnail_url && !failedThumbnailIds.has(asset.id)) {
      return (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={asset.attributes.thumbnail_url}
          alt={asset.attributes.name}
          className={`pointer-events-none ${fit}`}
          onError={() => handleThumbnailError(asset.id)}
        />
      )
    }
    return (
      <div className="absolute inset-0 flex flex-col items-center justify-center gap-1.5">
        <Icon className={`pointer-events-none text-subtle ${iconSize}`} />
        {iconSize !== 'h-5 w-5' && <span className="text-meta">{fileTypeLabel(asset.attributes.file_type)}</span>}
      </div>
    )
  }

  const thumbnailTitle = !librarySelectable
    ? isTouchDevice
      ? tAssets('grid.tooltips.tapToViewDetails')
      : tAssets('grid.tooltips.doubleClickToViewDetails')
    : isTouchDevice
      ? selecting
        ? tAssets('grid.tooltips.tapToSelect')
        : tAssets('grid.tooltips.tapToViewDetails')
      : tAssets('grid.tooltips.clickToSelect')
  const metaLine = (asset: Asset) => `${fileTypeLabel(asset.attributes.file_type)} · ${formatFileSize(asset.attributes.file_size)}`

  const selectedCount = librarySelectable ? selection.ids.size : 0
  // The count line and the selection bar share one row of fixed height, so selecting doesn't
  // move the assets; with a selection the row sticks to the top while scrolling.
  const showCountLine = librarySelectable || !category.startsWith('smart_folder_')
  const stopSelecting = () => {
    setSelection(emptySelection())
    setSelecting(false)
  }

  return (
    <div onClick={onBackgroundClick}>
      {showCountLine && (
        <div
          className={`mb-3 flex h-12 items-center justify-between gap-3 ${selectedCount > 0 ? 'sticky top-2 z-10' : ''}`}
          onClick={onBackgroundClick}
        >
          {selectedCount > 0 ? (
            <SelectionBar
              count={selectedCount}
              total={safeAssets.length}
              busy={selectionBusy}
              onSelectAll={() => setSelection(selectAll(order))}
              onClear={() => setSelection(emptySelection())}
              onDownload={downloadSelected}
              onCompare={comparePair ? () => setComparing(true) : undefined}
              onAddTags={canWrite(user) ? () => setAddingTags(true) : undefined}
              onDelete={deletableSelected.length > 0 ? () => setPendingDelete({ kind: 'selection' }) : undefined}
              onDone={isTouchDevice ? stopSelecting : undefined}
            />
          ) : (
            <>
              <p className="text-meta">
                {!category.startsWith('smart_folder_') && (
                  <>
                    {categoryLabel && <span className="font-sans text-muted">{categoryLabel} · </span>}
                    {tAssets('grid.assetCount', { count: safeAssets.length })}
                  </>
                )}
              </p>
              {isTouchDevice && librarySelectable && (
                <Button variant="ghost" size="sm" onClick={() => (selecting ? stopSelecting() : setSelecting(true))}>
                  {selecting ? tAssets('grid.doneSelecting') : tAssets('grid.select')}
                </Button>
              )}
            </>
          )}
        </div>
      )}

      {viewMode === 'list' ? (
        <ul className="divide-y divide-line border-y" onClick={onBackgroundClick}>
          {safeAssets.map((asset) => (
            // The whole row selects and opens, as in Finder's list view.
            <li
              key={asset.id}
              className={`group flex items-center gap-3 py-2 select-none [-webkit-touch-callout:none] cursor-pointer hover:bg-hover sm:px-2`}
              {...thumbnailHandlers(asset)}
              title={thumbnailTitle}
            >
              <div className={`asset-thumbnail h-12 w-12 shrink-0 rounded-thumb bg-sunken ${markClass(asset)}`}>
                <div className="asset-thumbnail-inner">{renderThumbnailContent(asset, 'small', 'h-5 w-5', '')}</div>
                {isVideo(asset) && (
                  <span className="pointer-events-none absolute right-0.5 bottom-0.5 flex h-4 w-4 items-center justify-center rounded-thumb bg-scrim text-on-scrim">
                    <PlayIcon className="h-3 w-3" aria-hidden />
                  </span>
                )}
                {renderMark(asset, true)}
              </div>

              <div className="min-w-0 flex-1">
                <div className="flex items-center gap-2">
                  <h3 className={`w-fit min-w-0 truncate text-sm font-medium ${nameClass(asset)}`} title={asset.attributes.name}>
                    {asset.attributes.name}
                  </h3>
                  {renderVersion(asset, 'shrink-0 rounded-full bg-sunken px-2 py-px text-muted')}
                </div>
                <p className="text-meta truncate">
                  {metaLine(asset)} · {formatDate(asset.attributes.created_at)}
                </p>
              </div>

              <div className="hidden max-w-[40%] shrink-0 md:block">{renderTags(asset)}</div>

              {showMenu && renderMenu(asset, buttonClass({ variant: 'ghost', icon: true }))}
            </li>
          ))}
        </ul>
      ) : (
        <div className={`grid ${size.gridCols} ${size.gridGap}`} onClick={onBackgroundClick}>
          {safeAssets.map((asset) => {
            const audioSize = thumbnailSize === 'full' ? 'xlarge' : thumbnailSize || 'medium'
            return (
              <div key={asset.id} className="group min-w-0">
                <div
                  className={`asset-thumbnail thumb-shadow ${size.aspect} w-full rounded-tile bg-sunken select-none [-webkit-touch-callout:none] cursor-pointer ${markClass(asset)}`}
                  {...thumbnailHandlers(asset)}
                  title={thumbnailTitle}
                >
                  <div className="asset-thumbnail-inner">
                    {renderThumbnailContent(asset, audioSize, size.iconSize, thumbnailSize === 'full' ? '!object-contain' : '')}
                  </div>

                  {isVideo(asset) && (
                    <span className="pointer-events-none absolute bottom-1.5 left-1.5 flex h-6 w-6 items-center justify-center rounded-control bg-scrim text-on-scrim">
                      <PlayIcon className="h-3.5 w-3.5" aria-hidden />
                    </span>
                  )}

                  {renderVersion(asset, 'absolute bottom-1.5 left-1.5 h-6 rounded-control bg-scrim px-1.5 text-on-scrim')}
                  {renderMark(asset)}
                  {showMenu && (
                    // Shown on hover and keyboard focus; always shown where there is no hover (touch).
                    <div className="absolute top-1.5 right-1.5 opacity-0 transition-opacity duration-100 group-focus-within:opacity-100 group-hover:opacity-100 has-[[data-open]]:opacity-100 [@media(hover:none)]:opacity-100">
                      {renderMenu(asset, overlayChip)}
                    </div>
                  )}
                </div>

                <div className="mt-2.5 min-w-0">
                  <h3 className={`w-fit max-w-full truncate ${nameClass(asset)} ${size.detail === 'name' ? 'text-xs' : 'text-sm'}`} title={asset.attributes.name}>
                    {asset.attributes.name}
                  </h3>
                  {size.detail !== 'name' && <p className="text-meta truncate">{metaLine(asset)}</p>}
                  {size.detail === 'full' && renderTags(asset)}
                </div>
              </div>
            )
          })}
        </div>
      )}

      {comparing && comparePair && (
        <CompareView assets={comparePair} onClose={() => setComparing(false)} onOpen={setSelectedAsset} paused={!!selectedAsset || !!pendingDelete} />
      )}
      {detailModal}
      {confirmDialog}
      {addingTags && <AddTagsDialog count={selectedCount} onCancel={() => setAddingTags(false)} onAdd={addTagsToSelected} />}
    </div>
  )
}
