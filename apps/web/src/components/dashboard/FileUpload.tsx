'use client'

import React, { useEffect, useState, useRef } from 'react'
import { XMarkIcon, CloudArrowUpIcon, DocumentIcon, PhotoIcon, VideoCameraIcon, MusicalNoteIcon } from '@heroicons/react/24/outline'
import { toast } from '@/lib/toast'
import { useTranslations } from 'next-intl'
import { UploadError, uploadInPieces, type DuplicateFile, type UploadDetails, type UploadState } from '@/lib/uploads'
import { useExifExtraction } from '@/hooks/useExifExtraction'
import { formatDamMaxFileSizeLabel, isDamFileTooLarge } from '@/lib/damUploadLimits'
import { useAppConfig } from '@/hooks/useAppConfig'
import { documentFoldersFromDrop, filesFromDrop, isSafariTempImage } from '@/lib/droppedFiles'
import { fileChecksum } from '@/lib/fileChecksum'
import { filenameKey, mayHaveVersions, refusalKey, versionsApi } from '@/lib/documentVersions'
import type { Asset } from '@/lib/dam/types'
import { canUpload, hasLocalPreview, UPLOAD_ACCEPT } from '@/lib/fileTypes'
import TagAutocompleteInput from '@/components/shared/TagAutocompleteInput'
import Modal from '@/components/ui/Modal'
import { Button, IconButton } from '@/components/ui/Button'

import SameNameDialog, { type SameNameAnswer } from './SameNameDialog'

interface FileUploadProps {
  onUploadSuccess: () => void
  onUploadComplete?: (assetIds: string[]) => void
  /** Files that weren't stored because the library has them. */
  onDuplicates?: (files: DuplicateFile[]) => void
  onClose: () => void
  /** Files dropped on the library before the dialog opened: listed straight away. */
  initialFiles?: File[]
}

interface FileWithPreview extends File {
  preview?: string
  progress?: number
  originalFilename?: string // Store original filename for Safari workaround
}

export default function FileUpload({ onUploadSuccess, onUploadComplete, onDuplicates, onClose, initialFiles }: FileUploadProps) {
  const tAssets = useTranslations('assets')
  const tCommon = useTranslations('common')
  const [files, setFiles] = useState<FileWithPreview[]>([])
  const [uploadTags, setUploadTags] = useState<string[]>([])
  const [uploading, setUploading] = useState(false)
  const [uploadProgress, setUploadProgress] = useState<number[]>([])
  const [uploadStates, setUploadStates] = useState<UploadState[]>([])
  const [dragOver, setDragOver] = useState(false)
  // Looking for documents with the same names, and the files to ask about (indexes into files).
  const [lookingUp, setLookingUp] = useState(false)
  const [questions, setQuestions] = useState<{ index: number; name: string; documents: Asset[] }[] | null>(null)
  const fileInputRef = useRef<HTMLInputElement>(null)
  const { extractExifData, extracting } = useExifExtraction()
  const { config } = useAppConfig()
  const maxSizeGB = config?.max_file_size_gb ?? null
  const maxSizeLabel = formatDamMaxFileSizeLabel(maxSizeGB)
  
  const handleFileSelect = (event: React.ChangeEvent<HTMLInputElement>) => {
    const selectedFiles = Array.from(event.target.files || [])
    // Safari bug fix: Try to capture original filename from input value before processing
    // Safari converts files to tempImage*.heic, so we try to extract original name
    const inputValue = event.target.value
    processFiles(selectedFiles, inputValue)
  }

  const handleDragOver = (e: React.DragEvent) => {
    e.preventDefault()
    e.stopPropagation()
    setDragOver(true)
  }

  const handleDragLeave = (e: React.DragEvent) => {
    e.preventDefault()
    e.stopPropagation()
    
    // Only set dragOver to false if we're actually leaving the drop zone
    // (not just moving to a child element)
    const rect = (e.currentTarget as HTMLElement).getBoundingClientRect()
    const x = e.clientX
    const y = e.clientY
    
    if (
      x < rect.left ||
      x > rect.right ||
      y < rect.top ||
      y > rect.bottom
    ) {
      setDragOver(false)
    }
  }

  const handleDrop = (e: React.DragEvent) => {
    e.preventDefault()
    e.stopPropagation()
    setDragOver(false)

    for (const { name, message } of documentFoldersFromDrop(e.dataTransfer)) toast.error(tAssets(message, { name }))
    const droppedFiles = filesFromDrop(e.dataTransfer)
    if (droppedFiles.length > 0) processFiles(droppedFiles)
  }

  // Extract original filename from Safari-modified filename
  // Safari converts files to tempImage*.heic, but we try to reconstruct from available data
  // IMPORTANT: If we can't recover the original filename, we keep the tempImage name
  // rather than using a generic fallback - the backend can try to fix it from the 'name' parameter
  const extractOriginalFilename = (file: File, inputValue?: string): string | null => {
    // Check if this is a Safari-modified filename
    if (isSafariTempImage(file.name)) {
      // Try multiple methods to extract original filename
      
      // Method 1: Try to extract from input value (might contain original path)
      if (inputValue) {
        // Input value might be like: "C:\fakepath\original.jpg" or "/path/original.jpg"
        const parts = inputValue.split(/[\\\/]/)
        const filenameFromPath = parts[parts.length - 1]
        // If the path contains a valid filename that's not the tempImage pattern, use it
        if (filenameFromPath && 
            filenameFromPath !== file.name && 
            !isSafariTempImage(filenameFromPath) &&
            filenameFromPath.length > 0 &&
            filenameFromPath !== 'fakepath') {
          return filenameFromPath
        }
      }
      
      // Method 2: Try webkitRelativePath (for drag & drop scenarios)
      if ((file as File & { webkitRelativePath?: string }).webkitRelativePath) {
        const webkitPath = (file as File & { webkitRelativePath?: string }).webkitRelativePath
        if (webkitPath && webkitPath !== file.name) {
          const parts = webkitPath.split('/')
          const filenameFromPath = parts[parts.length - 1]
          if (filenameFromPath && 
              !isSafariTempImage(filenameFromPath) &&
              filenameFromPath.length > 0) {
            return filenameFromPath
          }
        }
      }
      
      // Method 3: Try dataTransfer.items (for drag & drop with better metadata)
      // This won't work here since we don't have access to the event, but worth noting
      
      // If we can't recover the original name, return null
      // This tells us to use the tempImage name and let the backend handle it
      // The backend will use the 'name' parameter we send
      return null
    }
    
    // Not a Safari-modified filename, return as-is
    return file.name
  }

  const processFiles = (files: File[], inputValue?: string) => {
    // Validate file types
    const validFiles: File[] = []
    const invalidFiles: string[] = []
    
    files.forEach(file => {
      const validation = validateFileType(file)
      if (validation.valid) {
        validFiles.push(file)
      } else {
        invalidFiles.push(`${file.name}: ${validation.error}`)
      }
    })
    
    // Show errors for invalid files
    if (invalidFiles.length > 0) {
      toast.error(tAssets('upload.invalidFileTypes', { details: invalidFiles.join('\n') }))
    }
    
    // Add valid files with previews
    const filesWithPreviews = validFiles.map(file => {
      const fileWithPreview = file as FileWithPreview
      
      // Safari bug fix: Store original filename if Safari has modified it
      if (isSafariTempImage(file.name)) {
        const extractedName = extractOriginalFilename(file, inputValue)
        // If we extracted an original name, use it; otherwise keep the tempImage name
        // The backend will handle fixing it from the 'name' parameter
        fileWithPreview.originalFilename = extractedName || file.name
      } else {
        fileWithPreview.originalFilename = file.name
      }
      
      if (hasLocalPreview(file)) {
        fileWithPreview.preview = URL.createObjectURL(file)
      }
      fileWithPreview.progress = 0; // Initialize progress
      return fileWithPreview
    })
    
    if (filesWithPreviews.length > 0) {
      setFiles(prev => [...prev, ...filesWithPreviews])
      if (validFiles.length > 0) {
        toast.success(tAssets('upload.filesSelected', { count: filesWithPreviews.length }))
      }
    }
  }

  const removeFile = (index: number) => {
    const file = files[index]
    if (file.preview) {
      URL.revokeObjectURL(file.preview)
    }
    setFiles(prev => prev.filter((_, i) => i !== index))
    setUploadProgress(prev => prev.filter((_, i) => i !== index)) // Remove progress for deleted file
    setUploadStates(prev => prev.filter((_, i) => i !== index))
  }

  /**
   * Starts the upload, after asking about the files that have the name of a document in the
   * library. A file that is the same as that document isn't asked about: it's in the library.
   */
  const startUpload = async () => {
    const candidates = files.flatMap((file, index) => (mayHaveVersions(file) ? [{ file, index }] : []))
    if (candidates.length === 0) return handleUpload()
    setLookingUp(true)
    try {
      const found = await versionsApi.sameNames([...new Set(candidates.map(({ file }) => file.name))])
      const asked = []
      for (const { file, index } of candidates) {
        const documents = found.filter(({ filename }) => filenameKey(filename) === filenameKey(file.name)).map(({ asset }) => asset)
        if (documents.length === 0) continue
        const sameSize = documents.filter(({ attributes }) => attributes.checksum && attributes.byte_size === file.size)
        if (sameSize.length > 0) {
          const checksum = await fileChecksum(file)
          if (sameSize.some(({ attributes }) => attributes.checksum === checksum)) continue
        }
        asked.push({ index, name: file.name, documents })
      }
      if (asked.length > 0) setQuestions(asked)
      else await handleUpload()
    } catch (error) {
      console.error('Could not look for documents with the same names', error)
      toast.error(tAssets('upload.sameName.failed'))
    } finally {
      setLookingUp(false)
    }
  }

  /** versionOf: for a file's index, the document it is a new version of. */
  const handleUpload = async (versionOf: Map<number, Asset> = new Map()) => {
    if (files.length === 0) return

    setUploading(true)
    // Initialize true upload progress at start of upload only
    setUploadProgress(Array(files.length).fill(0))
    setUploadStates(Array(files.length).fill('sending'))
    const uploadSingleFile = async (file: FileWithPreview, index: number) => {
      // Safari bug fix: Use original filename if available
      // If originalFilename is set and not a tempImage name, use it
      // Otherwise, if current file.name is not tempImage, use it
      // Otherwise, keep the tempImage name; the backend uses the name we send
      const originalFilename = (file as FileWithPreview).originalFilename
      const displayName =
        originalFilename && !isSafariTempImage(originalFilename) ? originalFilename : file.name

      const details: UploadDetails = {
        name: displayName,
        description: `Uploaded ${displayName}`,
        tagNames: uploadTags,
      }
      const document = versionOf.get(index)
      if (document) details.checkIn = { assetId: document.id, baseVersion: document.attributes.version }

      // Image dimensions, read here so the grid can lay the photo out before its thumbnail exists.
      if (hasLocalPreview(file)) {
        try {
          const { dimensions } = await extractExifData(file)
          if (dimensions) {
            details.imageWidth = dimensions.width
            details.imageHeight = dimensions.height
          }
        } catch (error) {
          console.error('EXIF extraction error:', error)
          // Continue with upload even if EXIF extraction fails
        }
      }

      const setFileState = (state: UploadState) =>
        setUploadStates((prev) => {
          if (prev[index] === state) return prev
          const copy = [...prev]
          copy[index] = state
          return copy
        })

      try {
        const { assetId, duplicate } = await uploadInPieces(file, details, {
          onProgress: (sent) => {
            const percent = file.size ? Math.round((sent * 100) / file.size) : 100
            setUploadProgress((prev) => {
              if (prev[index] === percent) return prev
              const copy = [...prev]
              copy[index] = percent
              return copy
            })
          },
          onState: setFileState,
        })
        return { success: true, file: displayName, assetId: String(assetId), duplicate, version: !!document }
      } catch (error: unknown) {
        const errorMessage =
          error instanceof UploadError
            ? error.code === 'network' || error.code === 'timeout'
              ? tAssets('upload.connectionLost')
              : error.status === 500
                ? tAssets('upload.serverError')
                : document && refusalKey(error.code)
                  ? tAssets(`versions.errors.${refusalKey(error.code)!}`, { name: document.attributes.name })
                  : error.message
            : tAssets('upload.uploadFailed')
        return {
          success: false,
          file: file.name,
          error: errorMessage,
          assetId: null,
          duplicate: false,
          version: !!document
        }
      }
    }

    try {
      const results = []
      for (let index = 0; index < files.length; index += 1) {
        const file = files[index]
        const result = await uploadSingleFile(file, index)
        results.push(result)
      }
      
      const successful = results.filter(r => r.success)
      const failed = results.filter(r => !r.success)
      
      if (successful.length > 0) {
        // A new version that is the same as the latest one changes nothing.
        const unchanged = successful.filter((r) => r.version && r.duplicate).length
        const versions = successful.filter((r) => r.version && !r.duplicate).length
        const duplicates = successful.filter((r) => r.duplicate && !r.version)
        const added = successful.length - duplicates.length - versions - unchanged
        if (versions > 0) toast.success(tAssets('upload.sameName.added', { count: versions }))
        if (unchanged > 0) toast.info(tAssets('upload.sameName.unchanged', { count: unchanged }))
        if (added > 0) toast.success(tAssets('upload.successfullyUploaded', { count: added }))
        if (duplicates.length > 0) onDuplicates?.(duplicates.map((r) => ({ name: r.file, assetId: Number(r.assetId) })))
        
        const uploadedAssetIds = successful
          .map((result: { assetId?: string | null }) => result.assetId)
          .filter((assetId: string | null | undefined): assetId is string => !!assetId)
        
        if (uploadedAssetIds.length > 0) {
          onUploadComplete?.(uploadedAssetIds)
        }
        
        // Clear files and close modal first
        setFiles([])
        setUploadProgress([])
        setUploadStates([])
        onClose()
        
        // Delay refresh to allow thumbnails to be generated in background
        // Thumbnails are generated asynchronously, so we refresh immediately
        // and again after a short delay to catch newly generated thumbnails
        onUploadSuccess()
        
        // Refresh again after 3 seconds to pick up generated thumbnails
        setTimeout(() => {
          onUploadSuccess()
        }, 3000)
      }
      
      if (failed.length > 0) {
        toast.error(tAssets('upload.failedToUpload', { count: failed.length }))
        failed.forEach(f => toast.error(`${f.file}: ${f.error}`))
        
        // Only close if there were no successful uploads
        if (successful.length === 0) {
          setFiles([])
          setUploadProgress([])
          setUploadStates([])
          onClose()
        }
      }
      
    } catch (error) {
      console.error('Upload error:', error)
      toast.error(tAssets('upload.uploadFailed'))
    } finally {
      setUploading(false)
    }
  }

  const validateFileType = (file: File): { valid: boolean; error?: string } => {
    if (isDamFileTooLarge(file.size, maxSizeGB)) {
      return { valid: false, error: tAssets('upload.fileTooLarge', { maxSize: maxSizeLabel ?? '' }) }
    }

    if (!canUpload(file)) {
      return { valid: false, error: tAssets('upload.fileTypeNotSupported') }
    }

    return { valid: true }
  }

  const getFileIcon = (file: File) => {
    if (file.type.startsWith('image/')) {
      return <PhotoIcon className="h-8 w-8 text-subtle" />
    } else if (file.type.startsWith('video/')) {
      return <VideoCameraIcon className="h-8 w-8 text-subtle" />
    } else if (file.type.startsWith('audio/')) {
      return <MusicalNoteIcon className="h-8 w-8 text-subtle" />
    } else {
      return <DocumentIcon className="h-8 w-8 text-subtle" />
    }
  }

  const formatFileSize = (bytes: number) => {
    if (bytes === 0) return '0 Bytes'
    const k = 1024
    const sizes = ['Bytes', 'KB', 'MB', 'GB']
    const i = Math.floor(Math.log(bytes) / Math.log(k))
    return parseFloat((bytes / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i]
  }


  // List the files dropped on the library, once (React runs effects twice in development).
  const initialFilesAdded = useRef(false)
  useEffect(() => {
    if (initialFilesAdded.current || !initialFiles?.length) return
    initialFilesAdded.current = true
    processFiles(initialFiles)
    // processFiles reads only the current settings; this runs for the files the dialog opened with.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [initialFiles])

  return (
    <Modal
      title={tAssets('upload.modalTitle')}
      onClose={onClose}
      size="lg"
      dismissable={!uploading && !lookingUp}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={uploading || lookingUp}>
            {tCommon('cancel')}
          </Button>
          <Button onClick={startUpload} disabled={files.length === 0 || extracting} loading={uploading || lookingUp}>
            {uploading
              ? tAssets('upload.uploading')
              : extracting
                ? tAssets('upload.processing')
                : tAssets('upload.uploadButton', { count: files.length })}
          </Button>
        </>
      }
    >
      <div className="mb-5">
        <TagAutocompleteInput
          tags={uploadTags}
          onTagsChange={setUploadTags}
          label={tAssets('upload.applyTagsLabel')}
          hint={tAssets('upload.applyTagsHint')}
          placeholder={tAssets('upload.tagPlaceholder')}
          addButtonLabel={tAssets('upload.addTag')}
        />
      </div>

      {/* Upload Area */}
      <div
        className={`cursor-pointer rounded-card border-2 border-dashed p-8 text-center transition-colors ${
          dragOver ? 'border-accent bg-accent-subtle' : 'border-line-strong bg-sunken hover:bg-hover'
        }`}
        onClick={() => fileInputRef.current?.click()}
        onDragOver={handleDragOver}
        onDragLeave={handleDragLeave}
        onDrop={handleDrop}
      >
        <CloudArrowUpIcon className={`mx-auto mb-3 h-10 w-10 ${dragOver ? 'text-accent-text' : 'text-subtle'}`} aria-hidden />
        <p className={`mb-1 text-sm font-medium ${dragOver ? 'text-accent-text' : 'text-fg'}`}>
          {dragOver ? tAssets('upload.dropFilesHere') : tAssets('upload.clickToUpload')}
        </p>
        <p className="mb-2 text-sm text-muted">{tAssets('upload.dragAndDropHint')}</p>
        <p className="text-xs text-subtle">
          {maxSizeLabel ? tAssets('upload.supportsHint', { maxSize: maxSizeLabel }) : tAssets('upload.supportsHintNoLimit')}
        </p>
      </div>

      <input
        ref={fileInputRef}
        type="file"
        multiple
        className="hidden"
        accept={UPLOAD_ACCEPT}
        onChange={handleFileSelect}
      />

      {/* File List */}
      {files.length > 0 && (
        <div className="mt-5">
          <h3 className="mb-2 text-sm font-semibold text-fg">{tAssets('upload.selectedFiles', { count: files.length })}</h3>
          <ul className="max-h-56 space-y-2 overflow-y-auto">
            {files.map((file, index) => (
              <li key={index} className="flex items-center gap-3 rounded-control bg-sunken p-2.5">
                {file.preview ? (
                  // eslint-disable-next-line @next/next/no-img-element -- local blob preview
                  <img src={file.preview} alt={file.name} className="h-12 w-12 shrink-0 rounded-thumb object-cover" />
                ) : (
                  <span className="flex h-12 w-12 shrink-0 items-center justify-center">{getFileIcon(file)}</span>
                )}
                <div className="min-w-0 flex-1">
                  <p className="truncate text-sm text-fg">{(file as FileWithPreview).originalFilename || file.name}</p>
                  <p className="text-meta">{formatFileSize(file.size)}</p>
                  {uploading && uploadProgress[index] !== undefined && (
                    <div className="mt-1.5 h-1 w-full overflow-hidden rounded-full bg-line">
                      <div className="h-full rounded-full bg-accent" style={{ width: `${uploadProgress[index]}%` }} />
                    </div>
                  )}
                  {uploading && uploadStates[index] === 'waiting' && (
                    <p className="text-meta mt-1" role="status">{tAssets('upload.waitingForConnection')}</p>
                  )}
                  {uploading && uploadStates[index] === 'checking' && (
                    <p className="text-meta mt-1" role="status">{tAssets('upload.checking')}</p>
                  )}
                  {uploading && uploadStates[index] === 'finishing' && (
                    <p className="text-meta mt-1" role="status">{tAssets('upload.finishing')}</p>
                  )}
                </div>
                <IconButton aria-label={tAssets('upload.removeFile')} size="sm" onClick={() => removeFile(index)} disabled={uploading || lookingUp}>
                  <XMarkIcon className="h-4 w-4" aria-hidden />
                </IconButton>
              </li>
            ))}
          </ul>
        </div>
      )}

      {questions && (
        <SameNameDialog
          questions={questions}
          onCancel={() => setQuestions(null)}
          onAnswer={(answers: SameNameAnswer[]) => {
            const versionOf = new Map<number, Asset>()
            answers.forEach((document, i) => {
              if (document) versionOf.set(questions[i].index, document)
            })
            setQuestions(null)
            void handleUpload(versionOf)
          }}
        />
      )}
    </Modal>
  )
}
