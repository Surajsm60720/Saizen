import type { InstalledModule, ModuleCatalogEntry } from '@saizen/shared'

export type ModulesScope = 'sfw' | 'nsfw'

export function isNsfwEntry(entry: { nsfw?: boolean | null }): boolean {
  return entry.nsfw === true
}

export function asModuleList(value: unknown): InstalledModule[] {
  if (!Array.isArray(value)) return []
  return (value as InstalledModule[]).filter(
    (m) => m && typeof m === 'object' && typeof (m as InstalledModule).id === 'string'
  )
}

export function asCatalogList(value: unknown): ModuleCatalogEntry[] {
  return Array.isArray(value) ? (value as ModuleCatalogEntry[]) : []
}

/** Saizen plays direct video only. */
export function isTorrentEntry(e: ModuleCatalogEntry): boolean {
  return /torrent|magnet/i.test([e.id, e.sourceName, e.streamType].filter(Boolean).join(' '))
}

export function visibleCatalog(catalog: ModuleCatalogEntry[], scope: ModulesScope): ModuleCatalogEntry[] {
  const showNsfw = scope === 'nsfw'
  return catalog.filter((e) => {
    if ((e.status ?? '').toLowerCase() !== 'active') return false
    if ((e.type ?? '').toLowerCase() !== 'anime') return false
    if (!e.scriptUrl.toLowerCase().startsWith('https://')) return false
    if (isTorrentEntry(e)) return false
    if (showNsfw ? !isNsfwEntry(e) : isNsfwEntry(e)) return false
    return true
  })
}

export function filterInstalled(
  installed: InstalledModule[],
  opts: { scope: ModulesScope; query?: string; enabledOnly?: boolean }
): InstalledModule[] {
  const showNsfw = opts.scope === 'nsfw'
  const query = (opts.query ?? '').trim().toLowerCase()
  const scoped = installed.filter((m) => isNsfwEntry(m) === showNsfw)
  const base = scoped.filter((m) => !opts.enabledOnly || m.enabled)
  if (!query) return base
  return base.filter((m) => {
    const hay = [m.name, m.id, m.baseUrl ?? ''].filter(Boolean).join(' · ').toLowerCase()
    return hay.includes(query)
  })
}

/** The language family, so "English (SUB/DUB)" and "English" filter together. */
export function languageFamily(language?: string | null): string {
  const raw = (language ?? '').trim()
  if (!raw) return ''
  const base = raw.split(/[(/,|·-]/)[0]!.trim()
  if (!base) return raw
  return base.charAt(0).toUpperCase() + base.slice(1)
}

export type CatalogFilters = {
  scope: ModulesScope
  query?: string
  streamType?: string
  quality?: string
  language?: string
  workingOnly?: boolean
}

function hostOf(url?: string | null): string {
  if (!url) return ''
  try {
    return new URL(url).host
  } catch {
    return url
  }
}

/** English first, then sources that passed the library's check today, then by name. */
export function rankCatalog(entries: ModuleCatalogEntry[], preferredLanguage = 'English'): ModuleCatalogEntry[] {
  const preferred = preferredLanguage.toLowerCase()
  const rank = (e: ModuleCatalogEntry) =>
    (languageFamily(e.language).toLowerCase() === preferred ? 0 : 2) + (e.health === 'working' ? 0 : 1)
  return entries
    .map((entry, index) => ({ entry, index, rank: rank(entry) }))
    .sort((a, b) => a.rank - b.rank || a.entry.sourceName.localeCompare(b.entry.sourceName) || a.index - b.index)
    .map((item) => item.entry)
}

export function filterCatalog(catalog: ModuleCatalogEntry[], opts: CatalogFilters): ModuleCatalogEntry[] {
  const visible = visibleCatalog(catalog, opts.scope)
  const streamType = (opts.streamType ?? 'all').toLowerCase()
  const quality = (opts.quality ?? 'all').toLowerCase()
  const language = (opts.language ?? 'all').toLowerCase()
  const query = (opts.query ?? '').trim().toLowerCase()
  const base = visible.filter((e) => {
    if (streamType !== 'all' && !(e.streamType ?? '').toLowerCase().includes(streamType)) return false
    if (quality !== 'all' && !(e.quality ?? '').toLowerCase().includes(quality)) return false
    if (language !== 'all' && languageFamily(e.language).toLowerCase() !== language) return false
    if (opts.workingOnly && e.health !== 'working') return false
    return true
  })
  const matched = query
    ? base.filter((e) =>
        [e.sourceName, e.id, hostOf(e.baseUrl), e.language ?? ''].filter(Boolean).join(' · ').toLowerCase().includes(query)
      )
    : base
  return rankCatalog(matched)
}

/** "HLS/MP4" or "1080p - 720p" hold several values. */
export function splitValues(value?: string | null): string[] {
  return (value ?? '').split(/\s*[\/,|&]\s*|\s+-\s+/).map((part) => part.trim()).filter(Boolean)
}

function sortedValues(values: Iterable<string>): string[] {
  return [...new Set(values)].sort((a, b) => a.localeCompare(b))
}

export function catalogFilterOptions(catalog: ModuleCatalogEntry[], scope: ModulesScope) {
  const visible = visibleCatalog(catalog, scope)
  const streamTypes = new Map<string, string>()
  const qualities = new Map<string, string>()
  const languages: string[] = []
  for (const entry of visible) {
    for (const stream of splitValues(entry.streamType)) {
      if (!streamTypes.has(stream.toLowerCase())) streamTypes.set(stream.toLowerCase(), stream.toUpperCase())
    }
    for (const quality of splitValues(entry.quality)) {
      if (!qualities.has(quality.toLowerCase())) qualities.set(quality.toLowerCase(), quality)
    }
    const language = languageFamily(entry.language)
    if (language) languages.push(language)
  }
  const byNumber = (a: string, b: string) => (parseInt(b) || 0) - (parseInt(a) || 0) || a.localeCompare(b)
  return {
    streamTypes: sortedValues(streamTypes.values()),
    qualities: [...qualities.values()].sort(byNumber),
    languages: sortedValues(languages)
  }
}

export type ModuleFilterChip = { key: 'enabled' | 'stream' | 'quality' | 'language' | 'working'; label: string }

export function moduleFilterChips(opts: {
  enabledOnly?: boolean
  streamType?: string
  quality?: string
  language?: string
  workingOnly?: boolean
}): ModuleFilterChip[] {
  const chips: ModuleFilterChip[] = []
  if (opts.enabledOnly) chips.push({ key: 'enabled', label: 'Turned on' })
  if (opts.language && opts.language !== 'all') chips.push({ key: 'language', label: opts.language })
  if (opts.streamType && opts.streamType !== 'all') chips.push({ key: 'stream', label: opts.streamType.toUpperCase() })
  if (opts.quality && opts.quality !== 'all') chips.push({ key: 'quality', label: opts.quality })
  if (opts.workingOnly) chips.push({ key: 'working', label: 'Working today' })
  return chips
}

/** Catalog health in plain words. */
export function catalogHealthLabel(health?: ModuleCatalogEntry['health']): string {
  if (health === 'working') return 'Working today'
  if (health === 'unchecked') return 'Not checked today'
  return ''
}

/** One line about the catalog entry: language, stream type, quality. */
export function catalogDetail(entry: ModuleCatalogEntry): string {
  return [entry.language?.trim(), splitValues(entry.streamType).map((v) => v.toUpperCase()).join('/'), splitValues(entry.quality).join(', ')]
    .filter(Boolean)
    .join(' · ')
}

const LAST_RESULT: Record<NonNullable<InstalledModule['health']>['last'], string> = {
  ready: 'Last try played',
  noMatch: 'Last try didn’t find the title',
  missing: 'Last try didn’t have the episode',
  empty: 'Last try found no video',
  unavailable: 'Last try couldn’t reach the site',
  error: 'Last try failed'
}

/** Recent playback checks on this iPhone, in plain words. */
export function installedHealthLabel(health?: InstalledModule['health']): string {
  if (!health || health.attempts <= 0) return 'Not tried yet'
  const parts = [`Played ${health.successes} of ${health.attempts} recent tries`, LAST_RESULT[health.last] ?? '']
  if (health.height > 0) parts.push(`Up to ${health.height}p`)
  if (health.incomplete) parts.push('Some episodes missing')
  return parts.filter(Boolean).join(' · ')
}

/** Tone for a health line: true when recent tries mostly worked. */
export function installedHealthy(health?: InstalledModule['health']): boolean | null {
  if (!health || health.attempts <= 0) return null
  return health.successes * 2 >= health.attempts && health.last === 'ready'
}

/** The message shown after testing a source. */
export function testResultMessage(
  result: { ok: boolean; message: string; searchResults?: number },
  query: string
): { title: string; message: string } {
  const title = query ? `“${query}”` : 'the test title'
  if (result.ok) {
    const count = result.searchResults
    return {
      title: 'Source works',
      message: count != null ? `Found ${count} match${count === 1 ? '' : 'es'} for ${title} and opened a video.` : `Opened a video for ${title}.`
    }
  }
  const detail = result.message.replace(/\s*Check Health for details\.?/i, '').trim()
  return { title: 'Source didn’t work', message: `Couldn’t play ${title}.${detail ? '\n' + detail : ''}` }
}

/** Host of a script address, for confirmations. */
export function scriptHost(url: string): string {
  return hostOf(url)
}

/** A .json address is a catalog of sources; anything else is one source script. */
export function isCatalogUrl(url: string): boolean {
  return url.trim().toLowerCase().split(/[?#]/)[0]!.endsWith('.json')
}
