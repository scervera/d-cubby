'use client'

import { useCallback, useEffect, useState, type ComponentType } from 'react'
import { usePathname, useRouter, useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import {
  ArchiveBoxIcon,
  ArrowRightOnRectangleIcon,
  ArrowUturnLeftIcon,
  BuildingOfficeIcon,
  CalendarDaysIcon,
  ChartPieIcon,
  ComputerDesktopIcon,
  CpuChipIcon,
  DocumentIcon,
  DocumentDuplicateIcon,
  ExclamationCircleIcon,
  EyeIcon,
  FolderIcon,
  InboxArrowDownIcon,
  KeyIcon,
  LifebuoyIcon,
  MusicalNoteIcon,
  PhotoIcon,
  ServerStackIcon,
  TagIcon,
  UserCircleIcon,
  UserGroupIcon,
  UsersIcon,
  VideoCameraIcon,
} from '@heroicons/react/24/outline'

import DuplicateDropsModal from '@/components/watched-folders/DuplicateDropsModal'
import QuarantineModal from '@/components/watched-folders/QuarantineModal'
import { useAppConfig } from '@/hooks/useAppConfig'
import { useAuth } from '@/hooks/useAuth'
import { canWrite, isAdmin } from '@/lib/auth/permissions'
import { smartFoldersApi, type SmartFolder } from '@/lib/smartFoldersApi'
import { watchedFoldersApi } from '@/lib/watchedFoldersApi'

export type SidebarPage =
  | 'home'
  | 'assets'
  | 'recycle-bin'
  | 'smart-folders'
  | 'tags'
  | 'drop-zones'
  | 'events'
  | 'groups'
  | 'settings'
  | 'account'
  | 'help'

interface SharedSidebarProps {
  currentPage?: SidebarPage
  selectedCategory?: string
  onCategoryChange?: (category: string) => void
}

type Icon = ComponentType<{ className?: string }>
interface NavLink {
  id: string
  label: string
  icon: Icon
  href: string
}

/** Fired by pages that pin or unpin smart folders so the sidebar reloads its list. */
export const SMART_FOLDERS_CHANGED_EVENT = 'smartFoldersChanged'

// The current item is a neutral fill with its icon in the accent.
const itemClass = (active: boolean) =>
  `flex h-8 w-full items-center gap-2.5 rounded-control px-2 text-left text-sm transition-colors duration-100 ${
    active ? 'bg-hover font-medium text-fg' : 'text-muted hover:bg-hover hover:text-fg'
  }`
const iconClass = (active: boolean) => `h-4 w-4 shrink-0 ${active ? 'text-accent-text' : 'text-subtle'}`
const sectionLabelClass = 'mb-1 px-2 text-xs font-medium text-subtle'

export default function SharedSidebar({
  currentPage = 'assets',
  selectedCategory,
  onCategoryChange,
}: SharedSidebarProps) {
  const t = useTranslations('nav')
  const router = useRouter()
  const pathname = usePathname()
  const searchParams = useSearchParams()
  const { user, logout } = useAuth()
  const { config } = useAppConfig()
  const [pinnedFolders, setPinnedFolders] = useState<SmartFolder[]>([])

  const loadPinned = useCallback(async () => {
    try {
      setPinnedFolders(await smartFoldersApi.getSidebar())
    } catch {
      setPinnedFolders([])
    }
  }, [])

  useEffect(() => {
    loadPinned()
    window.addEventListener(SMART_FOLDERS_CHANGED_EVENT, loadPinned)
    return () => window.removeEventListener(SMART_FOLDERS_CHANGED_EVENT, loadPinned)
  }, [loadPinned])

  // The user's own network drops that couldn't be imported.
  const mayDrop = canWrite(user)
  const [quarantinedCount, setQuarantinedCount] = useState(0)
  const [quarantineOpen, setQuarantineOpen] = useState(false)
  const loadQuarantined = useCallback(async () => {
    try {
      setQuarantinedCount(mayDrop ? (await watchedFoldersApi.quarantined()).length : 0)
    } catch {
      setQuarantinedCount(0)
    }
  }, [mayDrop])
  useEffect(() => {
    loadQuarantined()
  }, [loadQuarantined])

  // And those the library already had.
  const [duplicateCount, setDuplicateCount] = useState(0)
  const [duplicatesOpen, setDuplicatesOpen] = useState(false)
  const loadDuplicates = useCallback(async () => {
    try {
      setDuplicateCount(mayDrop ? (await watchedFoldersApi.duplicateDrops()).total : 0)
    } catch {
      setDuplicateCount(0)
    }
  }, [mayDrop])
  useEffect(() => {
    loadDuplicates()
  }, [loadDuplicates])

  // Without a handler (e.g. first render), fall back to the URL's ?category / ?smart_folder.
  const activeCategory =
    selectedCategory ??
    (searchParams.get('smart_folder')
      ? `smart_folder_${searchParams.get('smart_folder')}`
      : searchParams.get('category') ?? 'all')

  const categories: NavLink[] = [
    { id: 'all', label: t('allAssets'), icon: FolderIcon, href: '/assets' },
    { id: 'image', label: t('images'), icon: PhotoIcon, href: '/assets?category=image' },
    { id: 'video', label: t('videos'), icon: VideoCameraIcon, href: '/assets?category=video' },
    { id: 'audio', label: t('audio'), icon: MusicalNoteIcon, href: '/assets?category=audio' },
    { id: 'document', label: t('documents'), icon: DocumentIcon, href: '/assets?category=document' },
  ]
  const organize: NavLink[] = [
    { id: 'smart-folders', label: t('smartFolders'), icon: CpuChipIcon, href: '/smart-folders' },
    { id: 'tags', label: t('tags'), icon: TagIcon, href: '/tags' },
    { id: 'drop-zones', label: t('dropZones'), icon: InboxArrowDownIcon, href: '/drop-zones' },
    // For those who may review what guests send, when Events are turned on.
    ...(config?.features.events && canWrite(user) ? [{ id: 'events', label: t('events'), icon: CalendarDaysIcon, href: '/events' }] : []),
    { id: 'groups', label: t('groups'), icon: UserGroupIcon, href: '/groups' },
    { id: 'recycle-bin', label: t('recycleBin'), icon: ArrowUturnLeftIcon, href: '/assets/recycle-bin' },
  ]
  const admin: NavLink[] = [
    { id: 'settings-users', label: t('users'), icon: UsersIcon, href: '/settings/users' },
    { id: 'settings-organization', label: t('organization'), icon: BuildingOfficeIcon, href: '/settings/organization' },
    { id: 'settings-watched-folders', label: t('watchedFolders'), icon: EyeIcon, href: '/settings/watched-folders' },
    { id: 'settings-duplicates', label: t('duplicates'), icon: DocumentDuplicateIcon, href: '/settings/duplicates' },
    { id: 'settings-backups', label: t('backups'), icon: ArchiveBoxIcon, href: '/settings/backups' },
    { id: 'settings-system', label: t('system'), icon: ServerStackIcon, href: '/settings/system' },
    { id: 'settings-overview', label: t('overview'), icon: ChartPieIcon, href: '/settings' },
  ]

  const onAssetsPage = currentPage === 'assets'
  const isCategoryActive = (id: string) => onAssetsPage && activeCategory === id
  const isPathActive = (href: string) => pathname === href

  const goCategory = (link: NavLink) => {
    if (onAssetsPage && onCategoryChange) onCategoryChange(link.id)
    else router.push(link.href)
  }

  const goSmartFolder = (folder: SmartFolder) => {
    if (onAssetsPage && onCategoryChange) onCategoryChange(`smart_folder_${folder.id}`)
    else router.push(`/assets?smart_folder=${folder.id}`)
  }

  const handleLogout = async () => {
    await logout()
    router.push('/login')
  }

  const renderLinks = (links: NavLink[], isActive: (link: NavLink) => boolean, onClick: (link: NavLink) => void) => (
    <ul className="space-y-0.5">
      {links.map((link) => {
        const active = isActive(link)
        const LinkIcon = link.icon
        return (
          <li key={link.id}>
            <button type="button" onClick={() => onClick(link)} className={itemClass(active)} aria-current={active ? 'page' : undefined}>
              <LinkIcon className={iconClass(active)} />
              <span className="truncate">{link.label}</span>
            </button>
          </li>
        )
      })}
    </ul>
  )

  return (
    <nav className="flex min-h-full flex-col gap-5" aria-label={t('mainNavigation')}>
      <section>
        <div className={sectionLabelClass}>{t('library')}</div>
        {renderLinks(categories, (l) => isCategoryActive(l.id), goCategory)}
      </section>

      {pinnedFolders.length > 0 && (
        <section>
          <div className={sectionLabelClass}>{t('pinnedSmartFolders')}</div>
          <ul className="space-y-0.5">
            {pinnedFolders.map((folder) => {
              const active = isCategoryActive(`smart_folder_${folder.id}`)
              return (
                <li key={folder.id}>
                  <button type="button" onClick={() => goSmartFolder(folder)} className={itemClass(active)} aria-current={active ? 'page' : undefined}>
                    <CpuChipIcon className={iconClass(active)} style={folder.color ? { color: folder.color } : undefined} />
                    <span className="truncate">{folder.name}</span>
                    {folder.asset_count > 0 && (
                      <span className="text-meta ml-auto">{folder.asset_count}</span>
                    )}
                  </button>
                </li>
              )
            })}
          </ul>
        </section>
      )}

      <section>
        <div className={sectionLabelClass}>{t('organize')}</div>
        {renderLinks(organize, (l) => isPathActive(l.href) || currentPage === l.id, (l) => router.push(l.href))}
      </section>

      {isAdmin(user) && (
        <section>
          <div className={sectionLabelClass}>{t('administration')}</div>
          {renderLinks(admin, (l) => isPathActive(l.href), (l) => router.push(l.href))}
        </section>
      )}

      <section className="mt-auto space-y-0.5 border-t pt-3">
        {user && (
          <>
            <div className="truncate px-2 pb-1 text-xs text-subtle">{user.email}</div>
            {quarantinedCount > 0 && (
              <button
                type="button"
                onClick={() => setQuarantineOpen(true)}
                className="flex h-8 w-full items-center gap-2.5 rounded-control bg-danger-subtle px-2 text-left text-sm font-medium text-danger-text"
              >
                <ExclamationCircleIcon className="h-4 w-4 shrink-0" aria-hidden />
                <span className="truncate">{t('notImported')}</span>
                <span className="ml-auto flex h-5 min-w-5 items-center justify-center rounded-full bg-danger px-1 text-xs tabular-nums text-on-danger">
                  {quarantinedCount}
                </span>
              </button>
            )}
            {duplicateCount > 0 && (
              <button
                type="button"
                onClick={() => setDuplicatesOpen(true)}
                className="mt-1 flex h-8 w-full items-center gap-2.5 rounded-control bg-accent-subtle px-2 text-left text-sm font-medium text-accent-text"
              >
                <DocumentDuplicateIcon className="h-4 w-4 shrink-0" aria-hidden />
                <span className="truncate">{t('alreadyInLibrary')}</span>
                <span className="ml-auto flex h-5 min-w-5 items-center justify-center rounded-full bg-accent px-1 text-xs tabular-nums text-on-accent">
                  {duplicateCount}
                </span>
              </button>
            )}
            <button type="button" onClick={() => router.push('/account')} className={itemClass(pathname === '/account')}>
              <UserCircleIcon className={iconClass(pathname === '/account')} />
              <span>{t('account')}</span>
            </button>
            {config?.features.desktop_sync && (
              <button type="button" onClick={() => router.push('/settings/devices')} className={itemClass(pathname === '/settings/devices')}>
                <ComputerDesktopIcon className={iconClass(pathname === '/settings/devices')} />
                <span>{t('devices')}</span>
              </button>
            )}
            {/* App passwords are for dropping files over WebDAV, which viewers can't do. */}
            {canWrite(user) && (
              <button type="button" onClick={() => router.push('/settings/app-passwords')} className={itemClass(pathname === '/settings/app-passwords')}>
                <KeyIcon className={iconClass(pathname === '/settings/app-passwords')} />
                <span>{t('appPasswords')}</span>
              </button>
            )}
            <button type="button" onClick={() => router.push('/help')} className={itemClass(pathname.startsWith('/help'))}>
              <LifebuoyIcon className={iconClass(pathname.startsWith('/help'))} />
              <span>{t('help')}</span>
            </button>
            <button type="button" onClick={handleLogout} className={itemClass(false)}>
              <ArrowRightOnRectangleIcon className={iconClass(false)} />
              <span>{t('logout')}</span>
            </button>
          </>
        )}
      </section>
      {quarantineOpen && <QuarantineModal onClose={() => setQuarantineOpen(false)} onChanged={loadQuarantined} />}
      {duplicatesOpen && <DuplicateDropsModal onClose={() => setDuplicatesOpen(false)} onChanged={loadDuplicates} />}
    </nav>
  )
}
