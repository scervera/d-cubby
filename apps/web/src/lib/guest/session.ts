import type { PendingSignup } from './api'

/** What this browser remembers about an event, so a reload or a trip to the Messages app loses nothing. */
export interface GuestSession {
  token?: string
  name?: string
  pending?: PendingSignup
}

const key = (eventToken: string) => `dcubby.guest.${eventToken}`

export function readSession(eventToken: string): GuestSession {
  try {
    return (JSON.parse(localStorage.getItem(key(eventToken)) ?? '{}') as GuestSession) ?? {}
  } catch {
    return {}
  }
}

export function writeSession(eventToken: string, session: GuestSession) {
  try {
    localStorage.setItem(key(eventToken), JSON.stringify(session))
  } catch {
    // Private browsing without storage: it lasts until the page is closed.
  }
}
