/** Addresses typed or pasted into one box: separated by commas, semicolons, spaces or lines. */
export function parseEmails(text: string): { valid: string[]; invalid: string[] } {
  // "Ann Lee <ann@example.com>", as mail apps copy it.
  const parts = text
    .split(/[,;\n]+/)
    .flatMap((part) => {
      const angled = /<([^<>\s]+)>/.exec(part)
      return angled ? [angled[1]] : part.split(/\s+/)
    })
    .map((part) => part.trim().toLowerCase())
    .filter(Boolean)
  const unique = [...new Set(parts)]
  const ok = (email: string) => /^[^\s@<>()",;:]+@[a-z0-9-]+(\.[a-z0-9-]+)+$/.test(email)
  return { valid: unique.filter(ok), invalid: unique.filter((email) => !ok(email)) }
}

/** An ISO time as a datetime-local input's value, in the viewer's time zone. */
export function toLocalInput(iso: string | Date): string {
  const d = new Date(iso)
  const two = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}T${two(d.getHours())}:${two(d.getMinutes())}`
}

/** The token in an invitation link (…/e/<token>). */
export const invitationToken = (url: string) => new URL(url).pathname.split('/').pop() ?? ''
