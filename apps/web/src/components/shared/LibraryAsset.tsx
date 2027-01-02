'use client'

import { useEffect, useRef, useState } from 'react'
import { useTranslations } from 'next-intl'

import AssetDetailModal from '@/components/dashboard/AssetDetailModal'
import { extractAssetFromApiPayload } from '@/components/dashboard/assetUtils'
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import { useAuth } from '@/hooks/useAuth'
import { useDownloadSettings } from '@/hooks/useDownloadSettings'
import { api, apiErrorMessage } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'
import type { Asset } from '@/lib/dam/types'
import { apiErrorCode } from '@/lib/documentVersions'
import { toast } from '@/lib/toast'

/** The library's asset details, opened by id from outside the library. */
export default function LibraryAsset({ assetId, onClose }: { assetId: number; onClose: () => void }) {
  const t = useTranslations('events')
  const tAssets = useTranslations('assets')
  const tCommon = useTranslations('common')
  const { user } = useAuth()
  const { downloadAsset } = useDownloadSettings()
  const [asset, setAsset] = useState<Asset | null>(null)
  const [confirming, setConfirming] = useState<{ asset: Asset; resolve: (deleted: boolean) => void } | null>(null)
  const [deleting, setDeleting] = useState(false)
  const close = useRef(onClose)
  close.current = onClose

  useEffect(() => {
    let cancelled = false
    api
      .get(API_ENDPOINTS.ASSETS.SHOW(assetId))
      .then(({ data }) => {
        const loaded = extractAssetFromApiPayload(data)
        if (!loaded) throw new Error('unexpected response')
        if (!cancelled) setAsset(loaded)
      })
      .catch((error) => {
        if (cancelled) return
        toast.error(apiErrorMessage(error, t('toasts.assetFailed')))
        close.current()
      })
    return () => {
      cancelled = true
    }
  }, [assetId, t])

  if (!asset) return null

  const download = async (target: Asset) => {
    if (!(await downloadAsset(target))) toast.error(tAssets('download.noUrl'))
  }

  const confirmDelete = async () => {
    if (!confirming) return
    setDeleting(true)
    try {
      await api.delete(API_ENDPOINTS.ASSETS.DELETE(confirming.asset.id))
      confirming.resolve(true)
    } catch (error) {
      toast.error(apiErrorCode(error) === 'checked_out' ? tAssets('versions.deleteRefused') : apiErrorMessage(error, tAssets('grid.deleteFailed')))
      confirming.resolve(false)
    } finally {
      setDeleting(false)
      setConfirming(null)
    }
  }

  return (
    <>
      <AssetDetailModal
        asset={asset}
        user={user}
        onClose={onClose}
        onDownload={download}
        onDelete={(target) => new Promise((resolve) => setConfirming({ asset: target, resolve }))}
        deletingAssetId={deleting ? confirming?.asset.id : null}
      />
      <ConfirmDialog
        open={!!confirming}
        title={tAssets('grid.confirmDeleteTitle')}
        body={tAssets('grid.confirmDeleteAsset')}
        cancelLabel={tCommon('cancel')}
        confirmLabel={tAssets('details.actions.delete')}
        loading={deleting}
        onCancel={() => {
          confirming?.resolve(false)
          setConfirming(null)
        }}
        onConfirm={confirmDelete}
      />
    </>
  )
}
