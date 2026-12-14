'use client'

import { useTranslations } from 'next-intl'
import { ClipboardDocumentIcon } from '@heroicons/react/24/outline'

import { Button } from '@/components/ui/Button'
import { toast } from '@/lib/toast'

/** A value to copy, such as an address or a password shown once, with a Copy button. */
export default function CopyValue({ value, label }: { value: string; label: string }) {
  const t = useTranslations('common')

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(value)
      toast.success(t('copied'))
    } catch {
      toast.error(t('copyFailed'))
    }
  }

  return (
    <div className="flex items-center gap-2">
      <input
        readOnly
        aria-label={label}
        value={value}
        onFocus={(e) => e.target.select()}
        className="min-w-0 flex-1 rounded-control border bg-sunken px-3 py-2 font-mono text-sm text-fg"
      />
      <Button variant="secondary" size="sm" onClick={copy}>
        <ClipboardDocumentIcon className="h-4 w-4" aria-hidden />
        {t('copy')}
      </Button>
    </div>
  )
}
