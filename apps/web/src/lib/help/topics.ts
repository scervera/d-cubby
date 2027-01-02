/**
 * The Help articles, in the order the Help page lists them. Each has a title and summary in
 * messages/<locale>/help.json (topics.<slug>) and a body in content/help/<locale>/<slug>.md.
 */
export const helpSections = [
  { id: 'basics', topics: ['getting-started', 'selecting-and-comparing', 'document-versions', 'roles-and-groups', 'tags-and-smart-folders', 'drop-zones', 'events'] },
  { id: 'connecting', topics: ['app-passwords', 'network-drops', 'trusting-the-server', 'mac-app'] },
  { id: 'admin', topics: ['watched-folders', 'duplicates', 'backups'] },
] as const

export type HelpSection = (typeof helpSections)[number]['id']
export type HelpTopic = (typeof helpSections)[number]['topics'][number]

export const helpTopics: readonly HelpTopic[] = helpSections.flatMap((section) => section.topics)

export function isHelpTopic(value: string): value is HelpTopic {
  return (helpTopics as readonly string[]).includes(value)
}

/** The Help page for a topic. */
export const helpHref = (topic: HelpTopic) => `/help/${topic}`
