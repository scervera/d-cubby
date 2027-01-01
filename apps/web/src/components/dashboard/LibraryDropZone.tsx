'use client'

import { useRef, useState, type DragEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { CloudArrowUpIcon } from '@heroicons/react/24/outline'
import { dragHasFiles, filesFromDrop, pixelmatorFoldersFromDrop } from '@/lib/droppedFiles'
import { toast } from '@/lib/toast'

interface LibraryDropZoneProps {
  children: ReactNode
  /** Off for people who can't upload, and while the upload dialog (with its own drop zone) is open. */
  enabled: boolean
  onDropFiles: (files: File[]) => void
}

/**
 * The library's grid or list: dragging files from the computer over it turns it into a drop
 * zone, and dropping them opens the upload dialog with them. Thumbnails dragged out of the grid
 * carry no files, so they don't set it off.
 */
export default function LibraryDropZone({ children, enabled, onDropFiles }: LibraryDropZoneProps) {
  const tAssets = useTranslations('assets')
  const [active, setActive] = useState(false)
  // dragenter and dragleave fire for every child the pointer crosses: count them.
  const depth = useRef(0)

  const handleDragEnter = (e: DragEvent) => {
    if (!enabled || !dragHasFiles(e.dataTransfer)) return
    e.preventDefault()
    depth.current += 1
    setActive(true)
  }

  const handleDragOver = (e: DragEvent) => {
    if (!enabled || !dragHasFiles(e.dataTransfer)) return
    // Without this the browser opens the file instead of dropping it here.
    e.preventDefault()
    e.dataTransfer.dropEffect = 'copy'
  }

  const handleDragLeave = (e: DragEvent) => {
    if (!enabled || !dragHasFiles(e.dataTransfer)) return
    depth.current = Math.max(depth.current - 1, 0)
    if (depth.current === 0) setActive(false)
  }

  const handleDrop = (e: DragEvent) => {
    if (!enabled || !dragHasFiles(e.dataTransfer)) return
    e.preventDefault()
    depth.current = 0
    setActive(false)
    for (const name of pixelmatorFoldersFromDrop(e.dataTransfer)) toast.error(tAssets('upload.pixelmatorFolder', { name }))
    const files = filesFromDrop(e.dataTransfer)
    if (files.length > 0) onDropFiles(files)
  }

  return (
    <div
      className="relative min-h-[50vh]"
      onDragEnter={handleDragEnter}
      onDragOver={handleDragOver}
      onDragLeave={handleDragLeave}
      onDrop={handleDrop}
    >
      {children}
      {enabled && active && (
        <div
          className="pointer-events-none absolute -inset-2 z-20 flex items-start justify-center rounded-card border-2 border-dashed border-accent bg-accent-subtle/90"
          role="status"
        >
          <div className="sticky top-1/3 mt-24 flex flex-col items-center gap-2 text-center">
            <CloudArrowUpIcon className="h-12 w-12 text-accent-text" aria-hidden />
            <p className="text-base font-medium text-accent-text">{tAssets('upload.dropToUpload')}</p>
            <p className="text-sm text-muted">{tAssets('upload.dropToUploadHint')}</p>
          </div>
        </div>
      )}
    </div>
  )
}
