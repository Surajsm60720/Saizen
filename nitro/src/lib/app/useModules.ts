import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import type { ExtraModuleCatalog, InstalledModule, ModuleCatalogEntry } from '@saizen/shared'
import { searchAnime, type AnimeMedia } from '@/lib/anilist'
import { isBlockedAdultText } from '@/lib/adult/genres'
import { getNative } from '@/lib/native'
import { whenBridgeReady } from '@/lib/native/ready'
import {
  asCatalogList,
  asModuleList,
  catalogFilterOptions,
  filterCatalog,
  filterInstalled,
  isNsfwEntry,
  isTorrentEntry,
  moduleFilterChips,
  isCatalogUrl,
  testResultMessage,
  type ModuleFilterChip,
  type ModulesScope
} from './modules'
import { streamMetadata } from './episodes'
import { resetModuleFilters, setModuleFilters, useModuleFilters } from './moduleFilters'

function messageOf(e: unknown): string {
  return e instanceof Error ? e.message : String(e)
}

export { isCatalogUrl }

/** The show a typed title means: its exact name, or else the best-known match. Text rank alone can pick a spin-off. */
export function pickNamed(media: AnimeMedia[], query: string): AnimeMedia | undefined {
  const plain = (name?: string | null) => (name ?? '').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '')
  return media.find(({ title }) => [title.romaji, title.english, title.native].some((name) => plain(name) === plain(query))) ?? media[0]
}

/** Sources list a title under different names, so a test needs all of them. */
async function testNames(query: string) {
  if (!query) return {}
  const media = await searchAnime(query, 1, { sort: 'POPULARITY_DESC' }).then(({ media }) => pickNamed(media, query), () => undefined)
  if (!media) return {}
  const { aliases, format } = streamMetadata(media)
  return { aliases, format, anilistId: media.id }
}

export type InstallOutcome = { installed: string[]; failed: Array<{ name: string; reason: string }> }

export function useModules(scope: ModulesScope) {
  const showNsfw = scope === 'nsfw'
  const filters = useModuleFilters(scope)
  const [installed, setInstalled] = useState<InstalledModule[]>([])
  const [catalog, setCatalog] = useState<ModuleCatalogEntry[]>([])
  const [extraCatalogs, setExtraCatalogs] = useState<ExtraModuleCatalog[]>([])
  const [loading, setLoading] = useState(true)
  const [loaded, setLoaded] = useState(false)
  const [busyId, setBusyId] = useState<string | null>(null)
  const [catalogError, setCatalogError] = useState('')
  const [error, setError] = useState('')
  const [search, setSearch] = useState('')
  const [bridgeReady, setBridgeReady] = useState(false)
  const busy = useRef(false)

  useEffect(() => {
    let active = true
    void whenBridgeReady().then(() => {
      if (active) setBridgeReady(true)
    })
    return () => {
      active = false
    }
  }, [])

  const refreshInstalled = useCallback(async () => {
    const native = getNative()
    setInstalled(native.listModules ? asModuleList(await native.listModules()) : [])
  }, [])

  const loadAll = useCallback(async () => {
    const native = getNative()
    setLoading(true)
    setError('')
    try {
      await refreshInstalled()
      if (native.listExtraModuleCatalogs) {
        try {
          const catalogs = await native.listExtraModuleCatalogs()
          setExtraCatalogs(Array.isArray(catalogs) ? catalogs : [])
        } catch {
          setExtraCatalogs([])
        }
      }
      if (native.browseModuleCatalog) {
        try {
          setCatalog(asCatalogList(await native.browseModuleCatalog()))
          setCatalogError('')
        } catch (e) {
          setCatalogError(messageOf(e))
        }
      }
    } catch (e) {
      setError(messageOf(e))
    } finally {
      setLoading(false)
      setLoaded(true)
    }
  }, [refreshInstalled])

  useEffect(() => {
    if (bridgeReady) void loadAll()
  }, [bridgeReady, loadAll])

  /** Runs one action at a time and keeps the list fresh afterwards. */
  async function run<T>(id: string, work: () => Promise<T>): Promise<T | undefined> {
    if (busy.current) return undefined
    busy.current = true
    setBusyId(id)
    setError('')
    try {
      return await work()
    } catch (e) {
      setError(messageOf(e))
      try {
        await refreshInstalled()
      } catch {
        /* keep the last list */
      }
      return undefined
    } finally {
      busy.current = false
      setBusyId(null)
    }
  }

  const scopedInstalled = useMemo(() => installed.filter((m) => isNsfwEntry(m) === showNsfw), [installed, showNsfw])
  const filteredInstalled = useMemo(
    () => filterInstalled(installed, { scope, query: search, enabledOnly: filters.enabledOnly }),
    [installed, scope, search, filters.enabledOnly]
  )
  const filteredCatalog = useMemo(
    () =>
      filterCatalog(catalog, {
        scope,
        query: search,
        streamType: filters.streamType,
        quality: filters.quality,
        language: filters.language,
        workingOnly: filters.workingOnly
      }),
    [catalog, scope, search, filters.streamType, filters.quality, filters.language, filters.workingOnly]
  )
  const options = useMemo(() => catalogFilterOptions(catalog, scope), [catalog, scope])
  const chips = useMemo(() => moduleFilterChips(filters), [filters])
  const installedIds = useMemo(() => new Set(installed.map((m) => m.id)), [installed])
  const catalogById = useMemo(() => new Map(catalog.map((entry) => [entry.id, entry])), [catalog])

  function removeChip(key: ModuleFilterChip['key']) {
    if (key === 'enabled') setModuleFilters(scope, { enabledOnly: false })
    if (key === 'stream') setModuleFilters(scope, { streamType: 'all' })
    if (key === 'quality') setModuleFilters(scope, { quality: 'all' })
    if (key === 'language') setModuleFilters(scope, { language: 'all' })
    if (key === 'working') setModuleFilters(scope, { workingOnly: false })
  }

  async function toggle(id: string, enabled: boolean) {
    const native = getNative()
    if (!native.setModuleEnabled) return
    await run(id, async () => {
      await native.setModuleEnabled!(id, enabled)
      await refreshInstalled()
    })
  }

  /** False when it failed or another change is still running. */
  async function remove(id: string): Promise<boolean> {
    const native = getNative()
    if (!native.removeModule) return false
    return (await run(id, async () => {
      await native.removeModule!(id)
      await refreshInstalled()
      return true
    })) ?? false
  }

  /** Swaps a source with its neighbour in this scope. Other-scope sources keep their places. */
  async function move(id: string, dir: -1 | 1) {
    const native = getNative()
    if (!native.reorderModules) return
    const ids = installed.map((m) => m.id)
    const current = scopedInstalled.findIndex((m) => m.id === id)
    const adjacent = scopedInstalled[current + dir]
    const idx = ids.indexOf(id)
    const swap = adjacent ? ids.indexOf(adjacent.id) : -1
    if (current < 0 || idx < 0 || swap < 0) return
    ;[ids[idx], ids[swap]] = [ids[swap]!, ids[idx]!]
    await run(id, async () => {
      const next = await native.reorderModules!(ids)
      if (Array.isArray(next) && next.length) setInstalled(asModuleList(next))
      else await refreshInstalled()
    })
  }

  async function testModule(id: string): Promise<{ title: string; message: string } | undefined> {
    const native = getNative()
    if (!native.testModule) return { title: 'Can’t test here', message: 'Testing sources needs the iPhone app.' }
    const query = filters.testQuery.trim()
    if (showNsfw && isBlockedAdultText(query)) return { title: 'Not tested', message: 'Try another title.' }
    return run(id, async () => {
      try {
        const result = await native.testModule!({ id, query: query || undefined, ...(showNsfw ? {} : await testNames(query)) })
        return testResultMessage(result, query)
      } catch (e) {
        return testResultMessage({ ok: false, message: messageOf(e) }, query)
      } finally {
        await refreshInstalled().catch(() => {})
      }
    })
  }

  async function installOne(entry: ModuleCatalogEntry) {
    const native = getNative()
    if (!native.installModule) throw new Error('Installing sources needs the iPhone app.')
    if (isNsfwEntry(entry) !== showNsfw) {
      throw new Error(showNsfw ? 'This source belongs in Settings → Modules.' : 'This source belongs in Adult → Modules.')
    }
    if (!entry.scriptUrl.toLowerCase().startsWith('https://')) throw new Error('This source doesn’t use a secure address.')
    if (isTorrentEntry(entry)) throw new Error('Torrent sources aren’t supported.')
    const next = await native.installModule({
      id: entry.id,
      scriptUrl: entry.scriptUrl,
      sourceName: entry.sourceName,
      baseUrl: entry.baseUrl ?? undefined,
      streamType: entry.streamType ?? undefined,
      status: entry.status ?? undefined,
      type: entry.type ?? undefined,
      quality: entry.quality ?? undefined,
      nsfw: isNsfwEntry(entry) || undefined
    })
    if (Array.isArray(next) && next.length) setInstalled(asModuleList(next))
  }

  /** Installs or updates several catalog sources, one after another. */
  async function installEntries(entries: ModuleCatalogEntry[]): Promise<InstallOutcome | undefined> {
    if (!entries.length) return { installed: [], failed: [] }
    return run(entries.length === 1 ? entries[0]!.id : 'batch', async () => {
      const outcome: InstallOutcome = { installed: [], failed: [] }
      for (const entry of entries) {
        try {
          await installOne(entry)
          outcome.installed.push(entry.sourceName)
        } catch (e) {
          outcome.failed.push({ name: entry.sourceName, reason: messageOf(e) })
        }
      }
      await refreshInstalled().catch(() => {})
      return outcome
    })
  }

  /** Installs a module script from an address. Catalog addresses are added as catalogs instead. */
  async function installFromUrl(url: string, name?: string): Promise<'module' | 'catalog' | undefined> {
    const native = getNative()
    const trimmed = url.trim()
    if (!trimmed.toLowerCase().startsWith('https://')) {
      setError('Use an address that starts with https://')
      return undefined
    }
    if (isCatalogUrl(trimmed)) {
      const added = await addExtraCatalog(trimmed)
      return added ? 'catalog' : undefined
    }
    if (!native.installModuleFromUrl) return undefined
    return run('custom', async () => {
      setInstalled(asModuleList(await native.installModuleFromUrl!({ url: trimmed, name: name?.trim() || undefined, nsfw: showNsfw || undefined })))
      return 'module' as const
    })
  }

  /** Adds a catalog and returns the sources it brought for this scope. */
  async function addExtraCatalog(catalogUrl: string): Promise<ModuleCatalogEntry[] | undefined> {
    const native = getNative()
    if (!native.addExtraModuleCatalog) return undefined
    const url = catalogUrl.trim()
    if (!url.toLowerCase().startsWith('https://')) {
      setError('Use an address that starts with https://')
      return undefined
    }
    return run('extra-catalog', async () => {
      const { catalogs, entries } = await native.addExtraModuleCatalog!(url)
      setExtraCatalogs(catalogs)
      const ids = new Set(entries.map((entry) => entry.id))
      setCatalog((current) => [...current.filter((entry) => !ids.has(entry.id)), ...entries])
      return entries.filter((entry) => isNsfwEntry(entry) === showNsfw)
    })
  }

  async function removeExtraCatalog(url: string): Promise<boolean> {
    const native = getNative()
    if (!native.removeExtraModuleCatalog) return false
    return (await run(url, async () => {
      setExtraCatalogs(await native.removeExtraModuleCatalog!(url))
      if (native.browseModuleCatalog) setCatalog(asCatalogList(await native.browseModuleCatalog()))
      return true
    })) ?? false
  }

  return {
    installed: scopedInstalled,
    catalog,
    extraCatalogs,
    loading,
    loaded,
    busyId,
    catalogError,
    error,
    clearError: () => setError(''),
    search,
    setSearch,
    filters,
    setFilters: (patch: Parameters<typeof setModuleFilters>[1]) => setModuleFilters(scope, patch),
    clearFilters: () => resetModuleFilters(scope),
    removeChip,
    chips,
    filteredInstalled,
    filteredCatalog,
    streamTypeOptions: options.streamTypes,
    qualityOptions: options.qualities,
    languageOptions: options.languages,
    installedIds,
    catalogById,
    loadAll,
    toggle,
    remove,
    move,
    testModule,
    installEntries,
    installFromUrl,
    addExtraCatalog,
    removeExtraCatalog,
    enabledNsfwCount: installed.filter((m) => m.enabled && isNsfwEntry(m)).length
  }
}
