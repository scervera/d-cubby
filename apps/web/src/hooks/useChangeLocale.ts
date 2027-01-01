'use client'

import { useRouter } from 'next/navigation'
import { useCallback, useState } from 'react'
import { useTranslations } from 'next-intl'

import { useAuth } from '@/hooks/useAuth'
import { LOCALE_COOKIE, type Locale } from '@/i18n/config'
import { api } from '@/lib/api'
import { API_ENDPOINTS } from '@/lib/config'
import { setCookie } from '@/lib/cookies'
import { toast } from '@/lib/toast'

/**
 * Switches the language the web app is shown in. Signed in, the choice is saved to the
 * user's profile (the same field as My account → Language), so it follows them to other
 * browsers; signed out, it is kept in this browser's cookie only.
 */
export function useChangeLocale() {
  const t = useTranslations('common.language')
  const router = useRouter()
  const { user, setUser } = useAuth()
  const [saving, setSaving] = useState(false)

  const changeLocale = useCallback(
    async (locale: Locale) => {
      if (user) {
        setSaving(true)
        try {
          const { data } = await api.patch(API_ENDPOINTS.USERS.ME, { user: { locale } })
          setCookie(LOCALE_COOKIE, locale)
          setUser(data.user) // AuthProvider renders the page again
        } catch {
          toast.error(t('saveFailed'))
          return
        } finally {
          setSaving(false)
        }
      } else {
        setCookie(LOCALE_COOKIE, locale)
        // The server renders the messages, so it has to render the page again.
        router.refresh()
      }
    },
    [user, setUser, router, t],
  )

  return { changeLocale, saving }
}
