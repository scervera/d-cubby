'use client'

import { useId, useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'

import { Button, FormError, TextAreaField, TextField } from '@/components/forms/fields'
import Modal from '@/components/ui/Modal'
import { useAppConfig } from '@/hooks/useAppConfig'
import { apiErrorMessage } from '@/lib/api'
import { eventsApi, type EventDetail } from '@/lib/events/api'
import { toLocalInput } from '@/lib/events/input'

// The API's defaults.
const MAX_FILES = 100
const MAX_SIZE_MB = 2048

/** Two weeks from now, at the end of the day. */
function defaultClosing() {
  const date = new Date()
  date.setDate(date.getDate() + 14)
  date.setHours(23, 59, 0, 0)
  return date
}

/** Create or edit an event. A new one is a draft until it's published. */
export default function EventFormModal({ event, onSaved, onClose }: { event: EventDetail | null; onSaved: (event: EventDetail) => void; onClose: () => void }) {
  const t = useTranslations('events')
  const tCommon = useTranslations('common')
  const { config } = useAppConfig()
  const formId = useId()
  const [name, setName] = useState(event?.name ?? '')
  const [description, setDescription] = useState(event?.description ?? '')
  const [closesAt, setClosesAt] = useState(() => toLocalInput(event?.closes_at ?? defaultClosing()))
  const [maxFiles, setMaxFiles] = useState(String(event?.max_files_per_guest ?? MAX_FILES))
  const [maxSize, setMaxSize] = useState(String(event?.max_file_size_mb ?? MAX_SIZE_MB))
  const [terms, setTerms] = useState(event?.terms ?? '')
  const [usedStarter, setUsedStarter] = useState(false)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    setSaving(true)
    const input = {
      name: name.trim(),
      description: description.trim(),
      closes_at: new Date(closesAt).toISOString(),
      max_files_per_guest: Number(maxFiles),
      max_file_size_mb: Number(maxSize),
      terms,
    }
    try {
      onSaved(event ? await eventsApi.update(event.id, input) : await eventsApi.create(input))
    } catch (err) {
      setError(apiErrorMessage(err, t('form.saveFailed')))
      setSaving(false)
    }
  }

  return (
    <Modal
      title={event ? t('form.editTitle') : t('form.createTitle')}
      onClose={onClose}
      size="lg"
      dismissable={!saving}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={saving}>
            {tCommon('cancel')}
          </Button>
          <Button type="submit" form={formId} loading={saving}>
            {event ? t('form.save') : t('create')}
          </Button>
        </>
      }
    >
      <form id={formId} onSubmit={handleSubmit} className="space-y-4">
        <TextField id="event-name" label={`${t('form.name')} *`} hint={t('form.nameHint')} value={name} onChange={(e) => setName(e.target.value)} maxLength={120} required autoFocus />
        <TextAreaField id="event-description" label={t('form.description')} hint={t('form.descriptionHint')} value={description} onChange={(e) => setDescription(e.target.value)} maxLength={2000} rows={2} />
        <div className="grid gap-4 sm:grid-cols-[1fr_8rem_8rem]">
          <TextField id="event-closes-at" type="datetime-local" label={`${t('form.closesAt')} *`} hint={t('form.closesAtHint')} value={closesAt} onChange={(e) => setClosesAt(e.target.value)} required />
          <TextField id="event-max-files" type="number" min={1} max={10000} label={t('form.maxFiles')} value={maxFiles} onChange={(e) => setMaxFiles(e.target.value)} required />
          <TextField id="event-max-size" type="number" min={1} max={102400} label={t('form.maxSize')} value={maxSize} onChange={(e) => setMaxSize(e.target.value)} required />
        </div>
        <div className="space-y-2">
          <TextAreaField
            id="event-terms"
            label={t('form.terms')}
            hint={event?.published_at ? t('form.termsHintSignedUp') : t('form.termsHint')}
            value={terms}
            onChange={(e) => setTerms(e.target.value)}
            maxLength={20000}
            rows={10}
          />
          {!terms.trim() && (
            <Button
              variant="secondary"
              size="sm"
              onClick={() => {
                setTerms(t('starterTerms', { organization: config?.organization?.name ?? '' }))
                setUsedStarter(true)
              }}
            >
              {t('form.useStarter')}
            </Button>
          )}
          {usedStarter && <p className="rounded-control bg-warning-subtle px-3 py-2 text-sm text-warning-text">{t('form.starterNote')}</p>}
        </div>
        <FormError message={error} />
      </form>
    </Modal>
  )
}
