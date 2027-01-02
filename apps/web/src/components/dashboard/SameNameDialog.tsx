'use client'

import { useId, useState } from 'react'
import { useTranslations } from 'next-intl'

import { CheckField } from '@/components/forms/fields'
import { Button } from '@/components/ui/Button'
import Modal from '@/components/ui/Modal'
import { useAuth } from '@/hooks/useAuth'
import type { Asset } from '@/lib/dam/types'
import { isCheckedOut, isCheckedOutBy, personName } from '@/lib/documentVersions'

import { formatDate } from './assetUtils'

/** A file to upload whose name some documents in the library have. */
export interface SameNameQuestion {
  name: string
  documents: Asset[]
}

/** For each question, the document the file is a new version of, or null for a file of its own. */
export type SameNameAnswer = Asset | null

/**
 * Before uploading: for each file with the name of a document in the library, whether it's a new
 * version of it. Nothing is chosen beforehand, because either answer could be the wrong one.
 */
export default function SameNameDialog({
  questions,
  onAnswer,
  onCancel,
}: {
  questions: SameNameQuestion[]
  onAnswer: (answers: SameNameAnswer[]) => void
  onCancel: () => void
}) {
  const t = useTranslations('assets.upload.sameName')
  const tVersions = useTranslations('assets.versions')
  const tCommon = useTranslations('common')
  const { user } = useAuth()
  const group = useId()
  const [answers, setAnswers] = useState<(SameNameAnswer | undefined)[]>(() => questions.map(() => undefined))

  /** Someone else is working on it, so it can't get a version now. */
  const taken = (asset: Asset) => isCheckedOut(asset) && !isCheckedOutBy(asset, user)
  const answer = (index: number, value: SameNameAnswer) => setAnswers((current) => current.map((old, i) => (i === index ? value : old)))
  const answered = answers.every((value) => value !== undefined)

  return (
    <Modal
      title={t('title')}
      onClose={onCancel}
      size="lg"
      footer={
        <>
          <Button variant="secondary" onClick={onCancel}>
            {tCommon('cancel')}
          </Button>
          <Button onClick={() => onAnswer(answers as SameNameAnswer[])} disabled={!answered}>
            {t('continue')}
          </Button>
        </>
      }
    >
      <p className="text-sm text-muted">{t('body', { count: questions.length })}</p>
      {questions.length > 1 && (
        <div className="mt-3 flex flex-wrap gap-2">
          <Button
            variant="secondary"
            size="sm"
            onClick={() => setAnswers(questions.map(({ documents }) => documents.find((asset) => !taken(asset)) ?? null))}
          >
            {t('allVersions')}
          </Button>
          <Button variant="secondary" size="sm" onClick={() => setAnswers(questions.map(() => null))}>
            {t('allNew')}
          </Button>
        </div>
      )}
      <ul className="mt-4 space-y-3">
        {questions.map(({ name, documents }, index) => (
          <li key={index} className="rounded-card border bg-surface p-3">
            <fieldset className="space-y-2">
              <legend className="mb-2 max-w-full truncate text-sm font-medium text-fg" title={name}>
                {name}
              </legend>
              {documents.map((asset) => (
                <CheckField
                  key={asset.id}
                  type="radio"
                  name={`${group}-${index}`}
                  checked={answers[index]?.id === asset.id}
                  onChange={() => answer(index, asset)}
                  disabled={taken(asset)}
                  label={t('newVersion', { name: asset.attributes.name, number: (asset.attributes.version ?? 1) + 1 })}
                  hint={
                    taken(asset)
                      ? t('taken', { name: personName(asset.attributes.checked_out_by) || tVersions('someone') })
                      : t('document', { id: asset.id, date: formatDate(asset.attributes.created_at), number: asset.attributes.version ?? 1 })
                  }
                />
              ))}
              <CheckField
                type="radio"
                name={`${group}-${index}`}
                checked={answers[index] === null}
                onChange={() => answer(index, null)}
                label={t('separate')}
                hint={t('separateHint')}
              />
            </fieldset>
          </li>
        ))}
      </ul>
    </Modal>
  )
}
