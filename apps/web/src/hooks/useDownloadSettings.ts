'use client'

import { api } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'

/** The filename in a Content-Disposition header (RFC 6266 filename* first). */
export function dispositionFilename(header: string | undefined | null): string | null {
  if (!header) return null
  const encoded = /filename\*=UTF-8''([^;]+)/i.exec(header)
  if (encoded) {
    try {
      return decodeURIComponent(encoded[1].trim())
    } catch {
      // fall through to the plain filename
    }
  }
  const plain = /filename="([^"]+)"/i.exec(header) ?? /filename=([^;]+)/i.exec(header)
  return plain ? plain[1].trim() : null
}

function saveBlob(blob: Blob, fileName: string) {
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = fileName
  link.style.display = 'none'
  document.body.appendChild(link)
  link.click()
  setTimeout(() => {
    link.remove()
    URL.revokeObjectURL(url)
  }, 1000)
}

/**
 * Downloads an asset file. Files are served from the app's own origin (Active Storage
 * proxy URLs under /rails/active_storage, signed, no auth header needed), so a link with
 * disposition=attachment is enough.
 */
export function useDownloadSettings() {
  const downloadFile = async (fileUrl: string, fileName: string): Promise<boolean> => {
    const url = new URL(fileUrl, window.location.origin)
    if (url.pathname.startsWith('/rails/active_storage/')) url.searchParams.set('disposition', 'attachment')

    const link = document.createElement('a')
    link.href = url.toString()
    link.download = fileName
    link.style.display = 'none'
    document.body.appendChild(link)
    link.click()
    setTimeout(() => link.remove(), 100)
    return true
  }

  /**
   * Downloads a copy of an image with the organization's watermark (GET /assets/:id/watermarked).
   * The endpoint needs the Authorization header, so the file is fetched and saved from memory.
   */
  const downloadWatermarked = async (assetId: string | number, fileName: string): Promise<void> => {
    let response
    try {
      response = await api.get<Blob>(API_ENDPOINTS.ASSETS.WATERMARKED(assetId), { responseType: 'blob' })
    } catch (error) {
      // Error bodies arrive as a Blob too: turn them back into JSON for apiErrorMessage.
      const failed = error as { response?: { data?: unknown } }
      if (failed.response?.data instanceof Blob) {
        try {
          failed.response.data = JSON.parse(await failed.response.data.text())
        } catch {
          // not JSON: leave it
        }
      }
      throw error
    }
    const header = response.headers?.['content-disposition'] as string | undefined
    saveBlob(response.data, dispositionFilename(header) ?? fileName)
  }

  return { downloadFile, downloadWatermarked }
}
