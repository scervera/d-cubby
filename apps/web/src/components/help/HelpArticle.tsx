import Link from 'next/link'
import Markdown, { type Components } from 'react-markdown'
import remarkGfm from 'remark-gfm'

import { TABLE } from '@/components/ui/table'

/**
 * A Help article's Markdown, drawn with the design system's type and tokens. Links to
 * pages of the app open in the same tab; links to other sites open in a new one.
 */
const components: Components = {
  h2: ({ children }) => <h2 className="mt-8 text-base font-semibold text-fg first:mt-0">{children}</h2>,
  h3: ({ children }) => <h3 className="mt-6 text-sm font-semibold text-fg">{children}</h3>,
  p: ({ children }) => <p className="mt-3 text-sm leading-6 text-fg">{children}</p>,
  ul: ({ children }) => <ul className="mt-3 list-disc space-y-1.5 pl-5 text-sm leading-6 text-fg">{children}</ul>,
  ol: ({ children }) => <ol className="mt-3 list-decimal space-y-1.5 pl-5 text-sm leading-6 text-fg">{children}</ol>,
  li: ({ children }) => <li className="pl-1 [&>ol]:mt-1.5 [&>p]:mt-0 [&>ul]:mt-1.5">{children}</li>,
  strong: ({ children }) => <strong className="font-semibold">{children}</strong>,
  code: ({ children }) => <code className="break-words rounded-thumb bg-sunken px-1 py-0.5 font-mono text-[0.85em]">{children}</code>,
  pre: ({ children }) => <pre className="mt-3 overflow-x-auto rounded-card bg-sunken p-3 text-sm [&>code]:bg-transparent [&>code]:p-0">{children}</pre>,
  blockquote: ({ children }) => (
    <div className="mt-4 rounded-card bg-accent-subtle px-4 py-1 pb-3 text-sm [&>p]:text-fg">{children}</div>
  ),
  a: ({ href = '', children }) =>
    href.startsWith('/') || href.startsWith('#') ? (
      <Link href={href} className="text-accent-text underline-offset-2 hover:underline">{children}</Link>
    ) : (
      <a href={href} target="_blank" rel="noreferrer" className="text-accent-text underline-offset-2 hover:underline">{children}</a>
    ),
  table: ({ children }) => (
    <div className={`mt-4 ${TABLE.wrap}`}>
      <table className={TABLE.table}>{children}</table>
    </div>
  ),
  thead: ({ children }) => <thead className={TABLE.head}>{children}</thead>,
  th: ({ children }) => <th className={TABLE.th}>{children}</th>,
  td: ({ children }) => <td className={`${TABLE.td} align-top`}>{children}</td>,
  tbody: ({ children }) => <tbody className={TABLE.body}>{children}</tbody>,
}

export default function HelpArticle({ markdown }: { markdown: string }) {
  return (
    <article className="rounded-card border bg-surface p-5 sm:p-6">
      <Markdown remarkPlugins={[remarkGfm]} components={components}>
        {markdown}
      </Markdown>
    </article>
  )
}
