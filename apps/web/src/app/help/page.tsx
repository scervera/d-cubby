import Link from 'next/link'
import { getTranslations } from 'next-intl/server'
import { ChevronRightIcon } from '@heroicons/react/24/outline'

import HelpShell from '@/components/help/HelpShell'
import { hiddenHelpTopics } from '@/lib/help/available'
import { helpHref, helpSections } from '@/lib/help/topics'

/** Help: every article, by section. */
export default async function HelpPage() {
  const t = await getTranslations('help')
  const hidden = await hiddenHelpTopics()
  return (
    <HelpShell title={t('title')} description={t('description')}>
      {helpSections.map((section) => (
        <section key={section.id} className="space-y-2">
          <h2 className="text-sm font-semibold text-fg">{t(`sections.${section.id}`)}</h2>
          <ul className="divide-y divide-line overflow-hidden rounded-card border bg-surface">
            {section.topics.filter((topic) => !hidden.includes(topic)).map((topic) => (
              <li key={topic}>
                <Link href={helpHref(topic)} className="flex items-center gap-3 px-4 py-3 transition-colors hover:bg-hover">
                  <span className="min-w-0 flex-1">
                    <span className="block text-sm font-medium text-fg">{t(`topics.${topic}.title`)}</span>
                    <span className="mt-0.5 block text-sm text-muted">{t(`topics.${topic}.summary`)}</span>
                  </span>
                  <ChevronRightIcon className="h-4 w-4 shrink-0 text-subtle" aria-hidden />
                </Link>
              </li>
            ))}
          </ul>
        </section>
      ))}
    </HelpShell>
  )
}
