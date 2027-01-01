/** File types the upload window takes, and what the app calls the formats whose type is no name. */

const UPLOAD_TYPES = new Set([
  'image/jpeg', 'image/png', 'image/gif', 'image/webp', 'image/tiff', 'image/bmp', 'image/heic', 'image/heif',
  'video/mp4', 'video/avi', 'video/mov', 'video/quicktime', 'video/x-m4v', 'video/m4v', 'video/wmv', 'video/flv', 'video/webm',
  'audio/mpeg', 'audio/wav', 'audio/x-wav', 'audio/ogg', 'audio/mp3', 'audio/aac', 'audio/flac',
  'audio/mp4', 'audio/m4a', 'audio/x-m4a',
  'application/pdf',
  'text/plain', 'text/csv', 'text/html',
  'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
])

/** Design files go by their extension: browsers report no type for most, and disagree on the rest. */
const DESIGN_EXTENSIONS = ['psd', 'psb', 'ai', 'ait', 'eps', 'indd', 'indt', 'idml', 'pxd', 'pxm']

/** Documents too: a browser knows the type of some only when a program for them is installed. */
const DOCUMENT_EXTENSIONS = [
  'doc', 'docx', 'dotx', 'xls', 'xlsx', 'xltx', 'ppt', 'pptx', 'potx', 'ppsx', 'txt', 'csv', 'epub', 'pages', 'numbers', 'key',
]

const extension = (filename: string) => /\.([^.]+)$/.exec(filename)?.[1].toLowerCase() ?? ''

export const isDesignFileName = (filename: string) => DESIGN_EXTENSIONS.includes(extension(filename))

export function canUpload(file: Pick<File, 'name' | 'type'>): boolean {
  return UPLOAD_TYPES.has(file.type) || isDesignFileName(file.name) || DOCUMENT_EXTENSIONS.includes(extension(file.name))
}

/** A file the browser can draw, for the picture beside it before it's uploaded. */
export function hasLocalPreview(file: Pick<File, 'name' | 'type'>): boolean {
  return file.type.startsWith('image/') && !isDesignFileName(file.name)
}

/**
 * The file chooser's `accept`. Wildcards for media: with exact image types, Safari 17+ converts
 * photos to HEIC and renames them to tempImage….heic.
 */
export const UPLOAD_ACCEPT = [
  'image/*', 'video/*', 'audio/*', 'application/pdf',
  ...[...DOCUMENT_EXTENSIONS, ...DESIGN_EXTENSIONS].map((ext) => `.${ext}`),
].join(',')

/** Design formats as the server names them. */
const DESIGN_TYPE_LABELS: Record<string, string> = {
  'image/vnd.adobe.photoshop': 'PSD',
  'image/x-pixelmator': 'PIXELMATOR',
  'application/illustrator': 'AI',
  'application/x-adobe-indesign': 'INDD',
  'application/vnd.adobe.indesign-idml-package': 'IDML',
  'application/postscript': 'EPS',
}

const OOXML = 'application/vnd.openxmlformats-officedocument.'

const DOCUMENT_TYPE_LABELS: Record<string, string> = {
  'application/msword': 'DOC',
  [`${OOXML}wordprocessingml.document`]: 'DOCX',
  [`${OOXML}wordprocessingml.template`]: 'DOTX',
  'application/vnd.ms-excel': 'XLS',
  [`${OOXML}spreadsheetml.sheet`]: 'XLSX',
  [`${OOXML}spreadsheetml.template`]: 'XLTX',
  'application/vnd.ms-powerpoint': 'PPT',
  [`${OOXML}presentationml.presentation`]: 'PPTX',
  [`${OOXML}presentationml.template`]: 'POTX',
  [`${OOXML}presentationml.slideshow`]: 'PPSX',
  'text/plain': 'TXT',
  'application/epub+zip': 'EPUB',
  'application/vnd.apple.pages': 'PAGES',
  'application/vnd.apple.numbers': 'NUMBERS',
  'application/vnd.apple.keynote': 'KEYNOTE',
}

/** A short name for a type, such as DOCX or PNG. */
export const typeLabel = (fileType: string | null | undefined): string | undefined =>
  DESIGN_TYPE_LABELS[fileType ?? ''] ?? DOCUMENT_TYPE_LABELS[fileType ?? ''] ?? fileType?.split('/')[1]?.toUpperCase()

/** Photoshop and Pixelmator files are images, but only their preview can be shown: no editing, no watermark. */
export const isDesignType = (fileType: string | null | undefined) => (fileType ?? '') in DESIGN_TYPE_LABELS
