import Link from 'next/link'
import { notFound } from 'next/navigation'
import { getLocale, getTranslations } from 'next-intl/server'
import { ArrowLeftIcon } from '@heroicons/react/24/outline'

import HelpArticle from '@/components/help/HelpArticle'
import HelpShell from '@/components/help/HelpShell'
import { isLocale, defaultLocale } from '@/i18n/config'
import { hiddenHelpTopics } from '@/lib/help/available'
import { readHelpArticle } from '@/lib/help/content'
import { isHelpTopic } from '@/lib/help/topics'

/** One Help article, in the viewer's language when it has been translated. */
export default async function HelpArticlePage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params
  if (!isHelpTopic(slug) || (await hiddenHelpTopics()).includes(slug)) notFound()
  const t = await getTranslations('help')
  const locale = await getLocale()
  const { markdown, translated } = await readHelpArticle(isLocale(locale) ? locale : defaultLocale, slug)

  return (
    <HelpShell
      title={t(`topics.${slug}.title`)}
      description={t(`topics.${slug}.summary`)}
      before={
        <Link href="/help" className="inline-flex items-center gap-1.5 text-sm text-muted hover:text-fg">
          <ArrowLeftIcon className="h-4 w-4" aria-hidden />
          {t('allTopics')}
        </Link>
      }
    >
      {!translated && <p className="rounded-card bg-sunken px-4 py-2 text-sm text-muted">{t('notTranslated')}</p>}
      <HelpArticle markdown={markdown} />
    </HelpShell>
  )
}
