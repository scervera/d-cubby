/**
 * D-cubby product brand: the glass D mark and the "D-cubby" wordmark.
 *
 * Both follow the theme through tokens (src/app/tokens.css): --logo-mark is the mark image
 * (smoked glass on light, white frosted glass on dark) and --logo-lettering fills the
 * wordmark's lettering, which is a transparent mask. Source artwork lives in /logos; the
 * web copies are in public/brand.
 */

const LETTERING_SRC = '/brand/d-cubby-lettering.png'
/** Width / height of public/brand/d-cubby-lettering.png. */
const LETTERING_RATIO = 550 / 128

/** The D mark alone. Size it with h-* (it is square). */
export function BrandMark({ className = 'h-7', label }: { className?: string; label?: string }) {
  return (
    <span
      {...(label ? { role: 'img', 'aria-label': label } : { 'aria-hidden': true })}
      className={`inline-block aspect-square shrink-0 select-none ${className}`}
      style={{ background: 'var(--logo-mark) center / contain no-repeat' }}
    />
  )
}

/**
 * Mark + lettering, laid out in the proportions of the master wordmark. `height` is the
 * mark's height in pixels; everything else scales from it.
 */
export function BrandWordmark({ height = 40, className = '' }: { height?: number; className?: string }) {
  const letteringHeight = Math.round(height * 0.55)
  const mask = `url(${LETTERING_SRC}) center / contain no-repeat`
  return (
    <span role="img" aria-label="D-cubby" className={`inline-flex shrink-0 items-center select-none ${className}`} style={{ height, gap: Math.round(height * 0.19) }}>
      <BrandMark className="h-full" />
      <span
        aria-hidden
        style={{
          height: letteringHeight,
          width: Math.round(letteringHeight * LETTERING_RATIO),
          // Lettering sits slightly low against the mark: the "y" descender hangs below the D's baseline.
          marginTop: Math.round(height * 0.08),
          backgroundColor: 'var(--logo-lettering)',
          mask,
          WebkitMask: mask,
        }}
      />
    </span>
  )
}
