import { headers } from 'next/headers'
import { getTranslations } from 'next-intl/server'

import AuthCard from '@/components/auth/AuthCard'
import { buttonClass } from '@/components/ui/Button'

// Reads the server's settings at request time, not at build time.
export const dynamic = 'force-dynamic'

/** "59:13:…" in groups of four bytes, so it can be read out and compared. */
function groupFingerprint(fp: string): string[] {
  const bytes = fp.toUpperCase().replace(/[^0-9A-F]/g, '').match(/.{2}/g) ?? []
  const groups: string[] = []
  for (let i = 0; i < bytes.length; i += 4) groups.push(bytes.slice(i, i + 4).join(':'))
  return groups
}

/**
 * Public page (no sign-in) for LAN HTTPS: hands out the root certificate of D-cubby's own
 * certificate authority and says how to trust it. Caddy serves it over plain HTTP too,
 * because a computer can't open the HTTPS site before it trusts that certificate, so it
 * uses nothing that needs a secure context.
 */
export default async function TrustPage() {
  const t = await getTranslations('auth.trust')
  const internal = process.env.CADDY_TLS === 'internal'
  const fingerprint = groupFingerprint(process.env.CADDY_LOCAL_CA_FINGERPRINT ?? '')
  const host = (await headers()).get('host')?.replace(/:\d+$/, '') ?? ''

  if (!internal) {
    return (
      <AuthCard title={t('title')}>
        <p className="text-sm text-muted">{t('notNeeded')}</p>
      </AuthCard>
    )
  }

  const steps = [
    { id: 'mac', title: t('macTitle'), body: t('macSteps') },
    { id: 'windows', title: t('windowsTitle'), body: t('windowsSteps') },
    { id: 'ios', title: t('iosTitle'), body: t('iosSteps') },
  ]

  return (
    <AuthCard title={t('title')} subtitle={t('subtitle')} wide>
      <div className="space-y-6">
        <div className="flex flex-wrap items-center gap-3">
          <a href="/dcubby-ca.crt" download="dcubby-ca.crt" className={buttonClass({ variant: 'primary' })}>
            {t('download')}
          </a>
          {host && (
            <a href={`https://${host}/`} className={buttonClass({ variant: 'secondary' })}>
              {t('open')}
            </a>
          )}
        </div>

        <section aria-labelledby="trust-fingerprint" className="space-y-2">
          <h2 id="trust-fingerprint" className="text-sm font-semibold text-fg">
            {t('fingerprintTitle')}
          </h2>
          {fingerprint.length > 0 ? (
            <p className="font-mono text-xs leading-relaxed break-all text-fg">
              {fingerprint.map((group, i) => (
                <span key={i} className="mr-2 inline-block whitespace-nowrap">
                  {group}
                </span>
              ))}
            </p>
          ) : (
            <p className="text-sm text-muted">{t('fingerprintMissing')}</p>
          )}
          <p className="text-sm text-muted">{t('fingerprintHelp')}</p>
        </section>

        {steps.map((step) => (
          <section key={step.id} aria-labelledby={`trust-${step.id}`} className="space-y-1.5">
            <h2 id={`trust-${step.id}`} className="text-sm font-semibold text-fg">
              {step.title}
            </h2>
            <ol className="list-decimal space-y-1 pl-5 text-sm text-muted">
              {step.body.split('\n').map((line, i) => (
                <li key={i}>{line}</li>
              ))}
            </ol>
          </section>
        ))}

        <p className="text-sm text-muted">{t('afterwards')}</p>
      </div>
    </AuthCard>
  )
}
