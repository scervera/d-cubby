'use client'

import { useEffect, useState } from 'react'

import { api } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'

/**
 * True for the DAM stream endpoint (GET /assets/:id/stream). It needs an Authorization header,
 * which <video> and <audio> elements can't send. Signed Active Storage URLs need nothing.
 */
export function isStreamUrl(url: string | null | undefined): boolean {
  if (!url) return false
  try {
    return /\/assets\/[^/]+\/stream$/.test(new URL(url, 'http://localhost').pathname)
  } catch {
    return false
  }
}

/**
 * A short-lived URL that streams the asset's file without the login token, from
 * GET /assets/:id/stream_url: a presigned storage URL, or /assets/:id/stream?st=<stream token>.
 * Null when the asset has no file or the user can't download it. version: an older version of
 * a document.
 */
export async function fetchStreamUrl(assetId: string | number, version?: number): Promise<string | null> {
  try {
    const response = await api.get(API_ENDPOINTS.ASSETS.STREAM_URL(assetId), { params: { version } })
    const url = response.data?.url
    return typeof url === 'string' && url ? url : null
  } catch {
    return null
  }
}

/**
 * The URL a media element should load for `url`: signed file URLs as they are, and the stream
 * endpoint swapped for one from GET /assets/:id/stream_url. Undefined while that is loading.
 */
export function usePlayableUrl(assetId: string | number, url: string | null | undefined): string | undefined {
  const key = `${assetId}|${url ?? ''}`
  const needsStreamUrl = isStreamUrl(url)
  const [fetched, setFetched] = useState<{ key: string; url: string | null } | null>(null)

  useEffect(() => {
    if (!needsStreamUrl) return
    let cancelled = false
    void fetchStreamUrl(assetId).then((streamUrl) => {
      if (!cancelled) setFetched({ key, url: streamUrl })
    })
    return () => {
      cancelled = true
    }
  }, [assetId, key, needsStreamUrl])

  if (!url) return undefined
  if (!needsStreamUrl) return url
  return fetched?.key === key ? (fetched.url ?? undefined) : undefined
}

/**
 * onError for a <video> or <audio> element: load a fresh URL from GET /assets/:id/stream_url and
 * resume where playback was. Covers a signed file URL the browser couldn't play and a stream URL
 * that expired (presigned URLs last 15 minutes, and storage checks them on every Range request).
 * Calls onGiveUp if the fresh URL fails as well, or none can be had.
 */
export function retryWithStreamUrl(media: HTMLMediaElement, assetId: string | number, onGiveUp?: () => void) {
  if (media.dataset.streamRetry) {
    onGiveUp?.()
    return
  }
  media.dataset.streamRetry = 'true'
  const resumeAt = media.currentTime
  void fetchStreamUrl(assetId).then((streamUrl) => {
    if (!streamUrl) {
      onGiveUp?.()
      return
    }
    media.addEventListener(
      'loadedmetadata',
      () => {
        if (resumeAt > 0) media.currentTime = resumeAt
      },
      { once: true },
    )
    // Once the new URL plays, a later expiry may be retried again.
    media.addEventListener('canplay', () => delete media.dataset.streamRetry, { once: true })
    media.src = streamUrl
    media.load()
  })
}
