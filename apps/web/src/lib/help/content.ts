import { readFile } from 'node:fs/promises'
import path from 'node:path'

import { defaultLocale, type Locale } from '@/i18n/config'
import type { HelpTopic } from './topics'

// Read at request time. next.config.ts traces this folder into the standalone build.
const HELP_ROOT = path.join(process.cwd(), 'content', 'help')

/**
 * A Help article's Markdown in the viewer's language, or in English when it hasn't been
 * translated. `translated` is false when the English text is shown instead.
 */
export async function readHelpArticle(locale: Locale, topic: HelpTopic): Promise<{ markdown: string; translated: boolean }> {
  if (locale !== defaultLocale) {
    try {
      return { markdown: await readFile(path.join(HELP_ROOT, locale, `${topic}.md`), 'utf8'), translated: true }
    } catch {
      // Falls through to English.
    }
  }
  return { markdown: await readFile(path.join(HELP_ROOT, defaultLocale, `${topic}.md`), 'utf8'), translated: locale === defaultLocale }
}
