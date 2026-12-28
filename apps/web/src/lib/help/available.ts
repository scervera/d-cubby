import type { HelpTopic } from './topics'

/**
 * Help topics about features that are turned off on this server, read on the web server
 * from the API's /config. Events are off unless EVENTS_ENABLED=true. Should the API not
 * answer, the topics are hidden.
 */
export async function hiddenHelpTopics(): Promise<HelpTopic[]> {
  return (await eventsEnabled()) ? [] : ['events']
}

async function eventsEnabled(): Promise<boolean> {
  const api = process.env.API_INTERNAL_URL ?? 'http://127.0.0.1:4081'
  try {
    const response = await fetch(`${api}/api/v1/config`, { cache: 'no-store', signal: AbortSignal.timeout(3000) })
    const config = (await response.json()) as { features?: { events?: boolean } }
    return config.features?.events === true
  } catch {
    return false
  }
}
