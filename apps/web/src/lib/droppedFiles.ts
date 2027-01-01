/** Safari renames some photos it hands over to tempImage….heic. */
export function isSafariTempImage(filename: string): boolean {
  return /^tempImage[a-zA-Z0-9]+\.heic$/i.test(filename)
}

/** True when a drag carries files from outside the page (not a thumbnail dragged out of the grid). */
export function dragHasFiles(dataTransfer: DataTransfer | null): boolean {
  return Boolean(dataTransfer && Array.from(dataTransfer.types).includes('Files'))
}

type DocumentFolder = { name: string; message: 'upload.pixelmatorFolder' | 'upload.iworkFolder' }

/**
 * The Pixelmator, Pages, Numbers and Keynote documents in a drop that are folders, with the
 * message (in assets.json) that says what to do. macOS shows both kinds as one file, but a
 * browser can't upload a folder, and filesFromDrop leaves it out.
 */
export function documentFoldersFromDrop(dataTransfer: DataTransfer): DocumentFolder[] {
  return Array.from(dataTransfer.items ?? []).flatMap((item): DocumentFolder[] => {
    const entry = item.kind === 'file' ? (item.webkitGetAsEntry?.() ?? (item as EntryItem).getAsEntry?.()) : null
    if (!entry?.isDirectory) return []
    if (/\.px[dm]$/i.test(entry.name)) return [{ name: entry.name, message: 'upload.pixelmatorFolder' }]
    return /\.(pages|numbers|key)$/i.test(entry.name) ? [{ name: entry.name, message: 'upload.iworkFolder' }] : []
  })
}

type EntryItem = DataTransferItem & { getAsEntry?: () => FileSystemEntry | null }

/**
 * The files of a drop. Each item's entry can keep a photo's real name where Safari has renamed
 * the file itself to tempImage….heic.
 */
export function filesFromDrop(dataTransfer: DataTransfer): File[] {
  const files: File[] = []
  for (const item of Array.from(dataTransfer.items ?? [])) {
    if (item.kind !== 'file') continue
    const file = item.getAsFile()
    if (!file) continue
    const entry = item.webkitGetAsEntry?.() ?? (item as EntryItem).getAsEntry?.()
    // A folder has no file contents of its own: leave it out.
    if (entry?.isDirectory) continue
    files.push(entry?.name && entry.name !== file.name && !isSafariTempImage(entry.name) ? new File([file], entry.name, { type: file.type }) : file)
  }
  return files.length > 0 ? files : Array.from(dataTransfer.files)
}
