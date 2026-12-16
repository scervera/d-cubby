'use client'

import { useEffect, useId, useState, type FormEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { ExclamationTriangleIcon } from '@heroicons/react/24/outline'

import { Button, CheckField, SelectField, TextField } from '@/components/forms/fields'
import Modal from '@/components/ui/Modal'
import { useAppConfig } from '@/hooks/useAppConfig'
import { groupsApi, type Group } from '@/lib/groupsApi'
import {
  watchedFoldersApi,
  type DropAccess,
  type ScanFrequencyUnit,
  type WatchedFolder,
  type WatchedFolderChoices,
  type WatchedFolderInput,
} from '@/lib/watchedFoldersApi'

const GB = 1024 * 1024 * 1024
/** The picker's "type a path" option. */
const TYPE_PATH = '__type_path__'

const code = (chunks: ReactNode) => <code className="rounded-thumb bg-sunken px-1 font-mono">{chunks}</code>
const baseName = (path: string) => path.replace(/\/+$/, '').split('/').pop() ?? ''

/** Create or edit a watched folder. */
export default function WatchedFolderForm({
  folder,
  onSubmit,
  onClose,
}: {
  folder: WatchedFolder | null
  onSubmit: (input: WatchedFolderInput) => Promise<void>
  onClose: () => void
}) {
  const t = useTranslations('watchedFolders')
  const tCommon = useTranslations('common')
  const [name, setName] = useState(folder?.name ?? '')
  const [path, setPath] = useState(folder?.path ?? '')
  const [frequency, setFrequency] = useState(folder?.scan_frequency_value ?? 5)
  const [unit, setUnit] = useState<ScanFrequencyUnit>(folder?.scan_frequency_unit ?? 'minutes')
  const [maxSizeGb, setMaxSizeGb] = useState(folder ? Math.max(1, Math.round(folder.max_file_size_bytes / GB)) : 10)
  const [autoTags, setAutoTags] = useState(folder?.auto_tags ?? '')
  const [active, setActive] = useState(folder?.active ?? true)
  const [networkDrops, setNetworkDrops] = useState(folder?.network_drops ?? false)
  const [dropAccess, setDropAccess] = useState<DropAccess>(folder?.drop_access ?? 'writers')
  const [dropGroupIds, setDropGroupIds] = useState<number[]>(folder?.drop_group_ids ?? [])
  const [groups, setGroups] = useState<Group[] | null>(null)
  const [saving, setSaving] = useState(false)
  const { config } = useAppConfig()
  // Drops can't be turned on (no HTTPS, or no drop volume); a folder that has them on can
  // still turn them off.
  const dropsUnavailable = config?.network_drops?.available === false
  const dropsReason = config?.network_drops?.reason
  const formId = useId()

  // The folders D-cubby can see, for the picker. Without them (still loading, failed, or none
  // attached) the path is typed.
  const [choices, setChoices] = useState<WatchedFolderChoices | null>(null)
  const [choicesFailed, setChoicesFailed] = useState(false)
  const [typing, setTyping] = useState(false)

  useEffect(() => {
    if (!networkDrops || dropAccess !== 'groups' || groups) return
    groupsApi
      .list()
      .then(setGroups)
      .catch(() => setGroups([]))
  }, [networkDrops, dropAccess, groups])

  const toggleGroup = (id: number, on: boolean) =>
    setDropGroupIds((ids) => (on ? [...new Set([...ids, id])] : ids.filter((g) => g !== id)))

  useEffect(() => {
    let cancelled = false
    watchedFoldersApi
      .choices()
      .then((result) => !cancelled && setChoices(result))
      .catch(() => !cancelled && setChoicesFailed(true))
    return () => {
      cancelled = true
    }
  }, [])

  const listed = choices?.folders ?? []
  const root = choices?.roots[0] ?? '/watched'
  const pathListed = listed.some((choice) => choice.path === path)
  const loadingChoices = !choices && !choicesFailed
  // An edited folder whose path isn't listed (say, deeper than the list goes) is typed.
  const picking = listed.length > 0 && !typing && (path === '' || pathListed)
  const noneAttached = !!choices && choices.roots.length > 0 && listed.length === 0

  const pick = (value: string) => {
    if (value === TYPE_PATH) {
      setTyping(true)
      if (!path) setPath(`${root}/`)
      return
    }
    // Name a new folder after the one picked, unless a name was typed.
    if (!name.trim() || name === baseName(path)) setName(baseName(value))
    setPath(value)
  }

  const optionLabel = (choicePath: string, depth: number) => '   '.repeat(depth - 1) + baseName(choicePath)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setSaving(true)
    try {
      await onSubmit({
        name: name.trim(),
        path: path.trim(),
        scan_frequency_value: frequency,
        scan_frequency_unit: unit,
        max_file_size_bytes: maxSizeGb * GB,
        auto_tags: autoTags.trim(),
        active,
        network_drops: networkDrops,
        drop_access: dropAccess,
        drop_group_ids: dropAccess === 'groups' ? dropGroupIds : [],
      })
    } finally {
      setSaving(false)
    }
  }

  return (
    <Modal
      title={folder ? t('form.editTitle') : t('form.createTitle')}
      onClose={onClose}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            {tCommon('cancel')}
          </Button>
          <Button type="submit" form={formId} loading={saving}>
            {folder ? t('form.update') : t('form.create')}
          </Button>
        </>
      }
    >
      <form id={formId} onSubmit={handleSubmit} className="space-y-4">
        {loadingChoices ? (
          <SelectField id="wf-path" label={t('form.pathLabel')} value="" disabled onChange={() => {}}>
            <option value="">{t('form.pickerLoading')}</option>
          </SelectField>
        ) : picking ? (
          <SelectField
            id="wf-path"
            label={t('form.pathLabel')}
            hint={
              <>
                {t.rich('form.pickerHint', { code })}
                {choices?.truncated && <> {t('form.truncated', { count: listed.length })}</>}
              </>
            }
            value={path}
            onChange={(e) => pick(e.target.value)}
            required
            autoFocus
          >
            <option value="" disabled>
              {t('form.pickerPlaceholder')}
            </option>
            {listed.map((choice) => {
              const taken = choice.in_use && choice.path !== folder?.path
              const label = optionLabel(choice.path, choice.depth)
              return (
                <option key={choice.path} value={choice.path} disabled={taken} title={choice.path}>
                  {taken ? t('form.pickerInUse', { path: label }) : label}
                </option>
              )
            })}
            <option value={TYPE_PATH}>{t('form.pickerOther')}</option>
          </SelectField>
        ) : (
          <div className="space-y-2">
            {noneAttached && (
              <div className="flex gap-2 rounded-card bg-warning-subtle p-3 text-sm text-fg">
                <ExclamationTriangleIcon className="h-5 w-5 shrink-0 text-warning-text" aria-hidden />
                <p>{t.rich('form.noneAttached', { code })}</p>
              </div>
            )}
            <TextField
              id="wf-path"
              label={t('form.pathLabel')}
              hint={t('form.pathHint')}
              value={path}
              onChange={(e) => setPath(e.target.value)}
              placeholder={`${root}/photos`}
              mono
              required
              autoFocus={typing}
            />
            {listed.length > 0 && (
              <button
                type="button"
                className="text-sm text-accent-text underline-offset-3 hover:underline"
                onClick={() => {
                  setTyping(false)
                  if (!pathListed) setPath('')
                }}
              >
                {t('form.backToList')}
              </button>
            )}
          </div>
        )}
        {picking && path && <p className="-mt-2 break-all font-mono text-xs text-muted">{path}</p>}
        <TextField
          id="wf-name"
          label={t('form.nameLabel')}
          value={name}
          onChange={(e) => setName(e.target.value)}
          required
          autoFocus={!loadingChoices && !picking && !typing}
        />
        <div className="grid grid-cols-2 gap-4">
          <TextField
            id="wf-frequency"
            label={t('form.frequencyLabel')}
            type="number"
            min={1}
            max={999}
            value={frequency}
            onChange={(e) => setFrequency(parseInt(e.target.value, 10) || 1)}
            required
          />
          <SelectField id="wf-unit" label={t('form.unitLabel')} value={unit} onChange={(e) => setUnit(e.target.value as ScanFrequencyUnit)}>
            <option value="minutes">{t('form.minutes')}</option>
            <option value="hours">{t('form.hours')}</option>
            <option value="days">{t('form.days')}</option>
          </SelectField>
        </div>
        <TextField
          id="wf-max"
          label={t('form.maxFileSizeLabel')}
          type="number"
          min={1}
          max={100}
          value={maxSizeGb}
          onChange={(e) => setMaxSizeGb(parseInt(e.target.value, 10) || 1)}
          required
        />
        <TextField
          id="wf-tags"
          label={t('form.autoTagsLabel')}
          hint={t('form.autoTagsHint')}
          value={autoTags}
          onChange={(e) => setAutoTags(e.target.value)}
          placeholder={t('form.autoTagsPlaceholder')}
        />
        <CheckField label={t('form.activeLabel')} checked={active} onChange={(e) => setActive(e.target.checked)} />

        <fieldset className="space-y-3 border-t pt-4">
          <legend className="sr-only">{t('drops.legend')}</legend>
          <CheckField
            label={t('drops.enable')}
            hint={dropsUnavailable && !networkDrops ? dropsReason : t('drops.enableHint')}
            checked={networkDrops}
            disabled={dropsUnavailable && !networkDrops}
            onChange={(e) => setNetworkDrops(e.target.checked)}
          />
          {networkDrops && (
            <div className="space-y-3 pl-6">
              <SelectField
                id="wf-drop-access"
                label={t('drops.accessLabel')}
                value={dropAccess}
                onChange={(e) => setDropAccess(e.target.value as DropAccess)}
              >
                <option value="writers">{t('drops.accessWriters')}</option>
                <option value="groups">{t('drops.accessGroups')}</option>
              </SelectField>
              {dropAccess === 'groups' && (
                <div className="space-y-2" role="group" aria-label={t('drops.groupsLabel')}>
                  {groups === null ? (
                    <p className="text-sm text-subtle">{t('drops.groupsLoading')}</p>
                  ) : groups.length === 0 ? (
                    <p className="text-sm text-subtle">{t('drops.noGroups')}</p>
                  ) : (
                    groups.map((group) => (
                      <CheckField
                        key={group.id}
                        label={group.name}
                        checked={dropGroupIds.includes(group.id)}
                        onChange={(e) => toggleGroup(group.id, e.target.checked)}
                      />
                    ))
                  )}
                </div>
              )}
              <p className="text-xs text-subtle">{t('drops.viewersNever')}</p>
            </div>
          )}
        </fieldset>
      </form>
    </Modal>
  )
}
