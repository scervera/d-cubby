/** 1536 -> "1.5 KB" (binary units). */
export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 B'
  const units = ['B', 'KB', 'MB', 'GB', 'TB']
  const exp = Math.min(Math.floor(Math.log(bytes) / Math.log(1024)), units.length - 1)
  const value = bytes / 1024 ** exp
  return `${value >= 10 || exp === 0 ? Math.round(value) : value.toFixed(1)} ${units[exp]}`
}

/**
 * A moment in the viewer's own time zone. next-intl's formatter uses the server's, so call
 * this only for data loaded in the browser.
 */
export function formatDateTime(iso: string, locale?: string): string {
  return new Date(iso).toLocaleString(locale, { dateStyle: 'medium', timeStyle: 'short' })
}

/**
 * When a photo was taken, as the clock read where it was taken: "2026-01-02 10:26:00 +0100" is
 * 10:26 for every viewer. `new Date(text).toLocaleString()` would convert it to the viewer's zone.
 */
export function formatPhotoTime(text: string, locale?: string): string {
  const parts = /^(\d{4})[-:](\d\d)[-:](\d\d)[T ](\d\d):(\d\d):(\d\d)/.exec(text)
  if (!parts) return text
  const [year, month, day, hour, minute, second] = parts.slice(1).map(Number)
  // UTC in and out, so nothing shifts.
  return new Date(Date.UTC(year, month - 1, day, hour, minute, second)).toLocaleString(locale, { timeZone: 'UTC' })
}

/** Exposure time in seconds, as a number or a fraction ("1/120", "2/1") -> "1/120s", "2s". */
export function formatShutterSpeed(value: string | number): string {
  const [numerator, denominator = 1] = String(value).split('/').map(Number)
  const seconds = numerator / denominator
  if (!Number.isFinite(seconds) || seconds <= 0) return String(value)
  // Cameras write exposures of about a third of a second and longer as decimals.
  return seconds < 0.3 ? `1/${Math.round(1 / seconds)}s` : `${Number(seconds.toFixed(1))}s`
}
