import { useCallback, useEffect, useMemo, useState } from 'react'
import type { ExtraModuleCatalog, InstalledModule, ModuleCatalogEntry } from '@saizen/shared'
import { getNative } from '@/lib/native'
import { whenBridgeReady } from '@/lib/native/ready'
import {
  asCatalogList,
  asModuleList,
  catalogFilterOptions,
  filterCatalog,
  filterInstalled,
  isNsfwEntry,
  moduleFilterChips,
  type ModulesScope
} from './modules'

export function useModules(scope: ModulesScope) {
  const showNsfw = scope === 'nsfw'
  const [installed, setInstalled] = useState<InstalledModule[]>([])
  const [catalog, setCatalog] = useState<ModuleCatalogEntry[]>([])
  const [extraCatalogs, setExtraCatalogs] = useState<ExtraModuleCatalog[]>([])
  const [loading, setLoading] = useState(true)
  const [busyId, setBusyId] = useState<string | null>(null)
  const [status, setStatus] = useState('')
  const [error, setError] = useState('')
  const [search, setSearch] = useState('')
  const [testQuery, setTestQuery] = useState(showNsfw ? 'Overflow' : 'Hyouge Mono')
  const [enabledOnly, setEnabledOnly] = useState(false)
  const [streamTypeFilter, setStreamTypeFilter] = useState('all')
  const [qualityFilter, setQualityFilter] = useState('all')
  const [bridgeReady, setBridgeReady] = useState(false)

  useEffect(() => {
    let active = true
    void whenBridgeReady().then(() => {
      if (active) setBridgeReady(true)
    })
    return () => {
      active = false
    }
  }, [])

  useEffect(() => {
    if (showNsfw) {
      setTestQuery((q) => (q.trim().toLowerCase() === 'naruto' || !q.trim() ? 'Overflow' : q))
    }
  }, [showNsfw])

  const refreshInstalled = useCallback(async () => {
    const native = getNative()
    if (!native.listModules) {
      setInstalled([])
      return
    }
    setInstalled(asModuleList(await native.listModules()))
  }, [])

  const loadAll = useCallback(async () => {
    const native = getNative()
    setLoading(true)
    setError('')
    try {
      if (native.listModules) setInstalled(asModuleList(await native.listModules()))
      else setInstalled([])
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
        } catch (e) {
          setCatalog([])
          setError(e instanceof Error ? e.message : String(e))
        }
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    if (bridgeReady) void loadAll()
  }, [bridgeReady, loadAll])

  const filteredInstalled = useMemo(
    () => filterInstalled(installed, { scope, query: search, enabledOnly }),
    [installed, scope, search, enabledOnly]
  )
  const filteredCatalog = useMemo(
    () => filterCatalog(catalog, { scope, query: search, streamType: streamTypeFilter, quality: qualityFilter }),
    [catalog, scope, search, streamTypeFilter, qualityFilter]
  )
  const options = useMemo(() => catalogFilterOptions(catalog, scope), [catalog, scope])
  const chips = useMemo(
    () => moduleFilterChips({ enabledOnly, streamType: streamTypeFilter, quality: qualityFilter }),
    [enabledOnly, streamTypeFilter, qualityFilter]
  )

  async function toggle(id: string, enabled: boolean) {
    const native = getNative()
    if (!native.setModuleEnabled) return
    setBusyId(id)
    setStatus('')
    try {
      await native.setModuleEnabled(id, enabled)
      await refreshInstalled()
    } catch (e) {
      setStatus(e instanceof Error ? e.message : String(e))
    } finally {
      setBusyId(null)
    }
  }

  async function remove(id: string) {
    const native = getNative()
    if (!native.removeModule) return
    setBusyId(id)
    setStatus('')
    try {
      await native.removeModule(id)
      await refreshInstalled()
    } catch (e) {
      setStatus(e instanceof Error ? e.message : String(e))
      try {
        await refreshInstalled()
      } catch {
        /* ignore */
      }
    } finally {
      setBusyId(null)
    }
  }

  async function move(id: string, dir: -1 | 1) {
    const native = getNative()
    if (!native.reorderModules) return
    const sourceOrder = installed.filter((m) => isNsfwEntry(m) === showNsfw)
    const ids = installed.map((m) => m.id)
    const idx = ids.indexOf(id)
    const current = sourceOrder.findIndex((m) => m.id === id)
    const adjacent = sourceOrder[current + dir]
    if (!adjacent) return
    const swap = ids.indexOf(adjacent.id)
    if (idx < 0 || swap < 0 || swap >= ids.length) return
    ;[ids[idx], ids[swap]] = [ids[swap]!, ids[idx]!]
    setBusyId(id)
    try {
      await native.reorderModules(ids)
      await refreshInstalled()
    } catch (e) {
      setStatus(e instanceof Error ? e.message : String(e))
      try {
        await refreshInstalled()
      } catch {
        /* ignore */
      }
    } finally {
      setBusyId(null)
    }
  }

  async function testModule(id: string, name: string) {
    const native = getNative()
    if (!native.testModule) {
      setStatus('Module testing needs the iOS app')
      return
    }
    setBusyId(id)
    setError('')
    setStatus(`Testing ${name}…`)
    try {
      const result = await native.testModule({ id, query: testQuery.trim() || undefined })
      setStatus(`${name}: ${result.message}`)
      await refreshInstalled()
    } catch (e) {
      setStatus(`${name}: ${e instanceof Error ? e.message : String(e)}`)
    } finally {
      setBusyId(null)
    }
  }

  async function installEntry(entry: ModuleCatalogEntry) {
    const native = getNative()
    if (!native.installModule) return
    setBusyId(entry.id)
    setStatus(`Installing ${entry.sourceName}…`)
    setError('')
    try {
      if (isNsfwEntry(entry) && !showNsfw) {
        setError('NSFW modules belong on Adult → Modules (enable Adult Mode first).')
        return
      }
      if (!isNsfwEntry(entry) && showNsfw) {
        setError('SFW modules belong on Settings → Modules.')
        return
      }
      await native.installModule({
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
      await refreshInstalled()
      setStatus(`Installed ${entry.sourceName}`)
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      try {
        await refreshInstalled()
      } catch {
        /* ignore */
      }
    } finally {
      setBusyId(null)
    }
  }

  async function installFromUrl(url: string, name?: string) {
    const native = getNative()
    if (!url.toLowerCase().startsWith('https://')) {
      setError('URL must be https://')
      return
    }
    if (url.toLowerCase().endsWith('.json') || url.toLowerCase().includes('/index.json')) {
      await addExtraCatalog(url)
      return
    }
    if (!native.installModuleFromUrl) return
    setBusyId('custom')
    setError('')
    setStatus('Installing custom module…')
    try {
      setInstalled(
        asModuleList(
          await native.installModuleFromUrl({
            url,
            name: name?.trim() || undefined,
            nsfw: showNsfw || undefined
          })
        )
      )
      setStatus('Installed custom module')
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      try {
        await refreshInstalled()
      } catch {
        /* ignore */
      }
    } finally {
      setBusyId(null)
    }
  }

  async function addExtraCatalog(catalogUrl: string) {
    const native = getNative()
    if (!native.addExtraModuleCatalog) return
    const url = catalogUrl.trim()
    if (!url.toLowerCase().startsWith('https://')) {
      setError('Catalog URL must be https://')
      return
    }
    setBusyId('extra-catalog')
    setError('')
    setStatus('Adding catalog…')
    try {
      const { catalogs, entries } = await native.addExtraModuleCatalog(url)
      setExtraCatalogs(catalogs)
      const ids = new Set(entries.map((entry) => entry.id))
      setCatalog((current) => [...current.filter((entry) => !ids.has(entry.id)), ...entries])
      if (showNsfw) {
        for (const entry of entries.filter(isNsfwEntry)) await installEntry(entry)
      } else {
        setStatus('Catalog added. Open Browse to install its sources.')
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setBusyId(null)
    }
  }

  async function removeExtraCatalog(url: string) {
    const native = getNative()
    if (!native.removeExtraModuleCatalog) return
    setBusyId(url)
    setError('')
    try {
      setExtraCatalogs(await native.removeExtraModuleCatalog(url))
      if (native.browseModuleCatalog) setCatalog(asCatalogList(await native.browseModuleCatalog()))
      setStatus('Catalog removed')
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setBusyId(null)
    }
  }

  return {
    installed,
    catalog,
    extraCatalogs,
    loading,
    busyId,
    status,
    error,
    search,
    setSearch,
    testQuery,
    setTestQuery,
    enabledOnly,
    setEnabledOnly,
    streamTypeFilter,
    setStreamTypeFilter,
    qualityFilter,
    setQualityFilter,
    filteredInstalled,
    filteredCatalog,
    streamTypeOptions: options.streamTypes,
    qualityOptions: options.qualities,
    chips,
    clearFilters: () => {
      setEnabledOnly(false)
      setStreamTypeFilter('all')
      setQualityFilter('all')
    },
    loadAll,
    toggle,
    remove,
    move,
    testModule,
    installEntry,
    installFromUrl,
    addExtraCatalog,
    removeExtraCatalog,
    enabledNsfwCount: installed.filter((m) => m.enabled && isNsfwEntry(m)).length
  }
}
