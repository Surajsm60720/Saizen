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

export function visibleCatalog(catalog: ModuleCatalogEntry[], scope: ModulesScope): ModuleCatalogEntry[] {
  const showNsfw = scope === 'nsfw'
  return catalog.filter((e) => {
    if ((e.status ?? '').toLowerCase() !== 'active') return false
    if ((e.type ?? '').toLowerCase() !== 'anime') return false
    if (!e.scriptUrl.toLowerCase().startsWith('https://')) return false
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

export function filterCatalog(
  catalog: ModuleCatalogEntry[],
  opts: { scope: ModulesScope; query?: string; streamType?: string; quality?: string }
): ModuleCatalogEntry[] {
  const visible = visibleCatalog(catalog, opts.scope)
  const streamType = opts.streamType ?? 'all'
  const quality = opts.quality ?? 'all'
  const query = (opts.query ?? '').trim().toLowerCase()
  const base = visible.filter((e) => {
    const streamOk =
      streamType === 'all' ||
      (e.streamType ?? '').toLowerCase().includes(streamType.toLowerCase())
    const qualityOk =
      quality === 'all' ||
      (e.quality ?? '').toLowerCase().includes(quality.toLowerCase())
    return streamOk && qualityOk
  })
  if (!query) return base
  return base.filter((e) => {
    let host = ''
    try {
      host = e.baseUrl ? new URL(e.baseUrl).host : ''
    } catch {
      host = e.baseUrl ?? ''
    }
    const hay = [e.sourceName, e.id, host].filter(Boolean).join(' · ').toLowerCase()
    return hay.includes(query)
  })
}

export function catalogFilterOptions(catalog: ModuleCatalogEntry[], scope: ModulesScope) {
  const visible = visibleCatalog(catalog, scope)
  const streamTypes = new Set<string>()
  const qualities = new Set<string>()
  for (const entry of visible) {
    const stream = entry.streamType?.trim()
    const quality = entry.quality?.trim()
    if (stream) streamTypes.add(stream)
    if (quality) qualities.add(quality)
  }
  return {
    streamTypes: [...streamTypes].sort((a, b) => a.localeCompare(b)),
    qualities: [...qualities].sort((a, b) => a.localeCompare(b))
  }
}

export function moduleFilterChips(opts: {
  enabledOnly?: boolean
  streamType?: string
  quality?: string
}): Array<{ key: string; label: string }> {
  const chips: Array<{ key: string; label: string }> = []
  if (opts.enabledOnly) chips.push({ key: 'enabled', label: 'Enabled only' })
  if (opts.streamType && opts.streamType !== 'all') chips.push({ key: 'stream', label: opts.streamType })
  if (opts.quality && opts.quality !== 'all') chips.push({ key: 'quality', label: opts.quality })
  return chips
}
