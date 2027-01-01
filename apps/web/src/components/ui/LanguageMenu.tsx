'use client'

import { CheckIcon, LanguageIcon } from '@heroicons/react/24/outline'
import { useLocale, useTranslations } from 'next-intl'

import { useChangeLocale } from '@/hooks/useChangeLocale'
import { localeNames } from '@/i18n/config'
import { languageChoices } from '@/lib/locale'

import { buttonClass } from './Button'
import { Menu, MenuItem } from './Menu'

/** Lets anyone, signed in or not, switch the language the app is shown in. */
export default function LanguageMenu() {
  const t = useTranslations('common.language')
  const current = useLocale()
  const { changeLocale, saving } = useChangeLocale()

  return (
    <Menu
      label={t('menuLabel')}
      button={<LanguageIcon className="h-5 w-5" aria-hidden />}
      buttonClassName={buttonClass({ variant: 'ghost', icon: true })}
    >
      {languageChoices(current).map((choice) => (
        <MenuItem
          key={choice.locale}
          disabled={saving}
          selected={choice.current}
          onClick={() => {
            if (!choice.current) void changeLocale(choice.locale)
          }}
          icon={choice.current ? <CheckIcon aria-hidden /> : <span className="h-4 w-4 shrink-0" aria-hidden />}
        >
          <span lang={choice.locale}>{localeNames[choice.locale]}</span>
        </MenuItem>
      ))}
    </Menu>
  )
}
