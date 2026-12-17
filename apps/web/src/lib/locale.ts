import { defaultLocale, isLocale, locales, type Locale } from '@/i18n/config'

/**
 * The language a signed-in user sees: their own choice, else the organization's default,
 * else English. Mirrors src/i18n/request.ts, which reads the cookie this value is stored in.
 */
export function localeForUser(userLocale: string | null | undefined, organizationLocale: string | null | undefined): Locale {
  if (isLocale(userLocale)) return userLocale
  if (isLocale(organizationLocale)) return organizationLocale
  return defaultLocale
}

/** The languages a picker offers, each with whether it is the one in use. */
export function languageChoices(current: string): { locale: Locale; current: boolean }[] {
  return locales.map((locale) => ({ locale, current: locale === current }))
}
