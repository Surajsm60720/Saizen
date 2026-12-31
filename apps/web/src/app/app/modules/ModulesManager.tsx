'use client'

import { useCallback, useEffect, useMemo, useState } from 'react'
import Link from 'next/link'
import { ChevronDown, ChevronLeft, ChevronUp, RefreshCw, SlidersHorizontal, X } from 'lucide-react'
import type { ExtraModuleCatalog, InstalledModule, ModuleCatalogEntry } from '@saizen/shared'
import { PageHeader } from '@/components/saizen'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Switch } from '@/components/ui/switch'
import { Label } from '@/components/ui/label'
import { Input } from '@/components/ui/input'
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle
} from '@/components/ui/sheet'
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs'
import { searchAnime, type AnimeMedia } from '@/lib/anilist'
import { isBlockedAdultText } from '@/lib/adult/genres'
import { getNative } from '@/lib/native'
import { whenBridgeReady } from '@/lib/native/ready'

const selectClass =
  'h-11 w-full appearance-none rounded-lg border border-white/10 bg-[#1c1c1e] bg-[length:1rem] bg-[right_0.65rem_center] bg-no-repeat px-3 pr-9 text-base text-foreground outline-none focus-visible:border-primary/50 focus-visible:ring-2 focus-visible:ring-primary/25'

const selectChevron = {
  backgroundImage:
    "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='16' height='16' viewBox='0 0 24 24' fill='none' stroke='%239a9a9a' stroke-width='2'%3E%3Cpath d='m7 15 5 5 5-5'/%3E%3Cpath d='m7 9 5-5 5 5'/%3E%3C/svg%3E\")"
} as const

function isNsfwEntry(entry: { nsfw?: boolean | null }): boolean {
  return entry.nsfw === true
}

/** Capacitor / bridge quirks must never leave us with a non-array (renders crash). */
function asModuleList(value: unknown): InstalledModule[] {
  if (!Array.isArray(value)) return []
  return (value as InstalledModule[]).filter(
    (m) => m && typeof m === 'object' && typeof (m as InstalledModule).id === 'string'
  )
}

function asCatalogList(value: unknown): ModuleCatalogEntry[] {
  return Array.isArray(value) ? (value as ModuleCatalogEntry[]) : []
}

/** The show a typed title means: its exact name, or else the best-known match. Text rank alone can pick a spin-off. */
function pickNamed(media: AnimeMedia[], query: string): AnimeMedia | undefined {
  const plain = (name?: string | null) => (name ?? '').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '')
  return media.find(({ title }) => [title.romaji, title.english, title.native].some((name) => plain(name) === plain(query))) ?? media[0]
}

/** Sources list a title under different names, so a test needs all of them. */
async function testNames(query: string) {
  if (!query) return {}
  const media = await searchAnime(query, 1, { sort: 'POPULARITY_DESC' }).then(({ media }) => pickNamed(media, query), () => undefined)
  if (!media) return {}
  const { romaji, english, native } = media.title
  return {
    aliases: [romaji, english, ...(media.synonyms ?? []).slice(0, 2), native].filter((name): name is string => !!name?.trim()),
    format: media.format ?? undefined,
    anilistId: media.id
  }
}

export type ModulesScope = 'sfw' | 'nsfw'

export function ModulesManager({ scope }: { scope: ModulesScope }) {
  const showNsfw = scope === 'nsfw'
  const [installed, setInstalled] = useState<InstalledModule[]>([])
  const [catalog, setCatalog] = useState<ModuleCatalogEntry[]>([])
  const [extraCatalogs, setExtraCatalogs] = useState<ExtraModuleCatalog[]>([])
  const [loading, setLoading] = useState(true)
  const [busyId, setBusyId] = useState<string | null>(null)
  const [status, setStatus] = useState('')
  const [error, setError] = useState('')
  const [search, setSearch] = useState('')
  const [testQuery, setTestQuery] = useState(showNsfw ? 'Overflow' : "Frieren: Beyond Journey's End")
  const [tab, setTab] = useState<'installed' | 'browse' | 'health'>('installed')
  const [enabledOnly, setEnabledOnly] = useState(false)
  const [streamTypeFilter, setStreamTypeFilter] = useState('all')
  const [qualityFilter, setQualityFilter] = useState('all')
  const [filtersOpen, setFiltersOpen] = useState(false)
  const [addOpen, setAddOpen] = useState(false)
  const [catalogUrlOpen, setCatalogUrlOpen] = useState(false)
  const [customUrl, setCustomUrl] = useState('')
  const [customName, setCustomName] = useState('')
  const [extraCatalogUrl, setExtraCatalogUrl] = useState('')

  const [bridge, setBridge] = useState<ReturnType<typeof getNative> | null>(null)
  const native = bridge ?? getNative()
  const isApp = bridge?.isApp ?? false

  useEffect(() => {
    let active = true
    void whenBridgeReady().then(() => {
      if (active) setBridge(getNative())
    })
    return () => { active = false }
  }, [])

  useEffect(() => {
    if (showNsfw) {
      setTestQuery((q) =>
        q.trim().toLowerCase() === 'naruto' || !q.trim() ? 'Overflow' : q
      )
    }
  }, [showNsfw])

  const refreshInstalled = useCallback(async () => {
    if (!native.listModules) {
      setInstalled([])
      return
    }
    const list = await native.listModules()
    setInstalled(asModuleList(list))
  }, [native])

  const loadAll = useCallback(async () => {
    setLoading(true)
    setError('')
    try {
      if (native.listModules) {
        setInstalled(asModuleList(await native.listModules()))
      } else {
        setInstalled([])
      }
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
  }, [native])

  useEffect(() => {
    if (bridge) void loadAll()
  }, [bridge, loadAll])

  const installedIds = useMemo(() => new Set(installed.map((m) => m.id)), [installed])

  const catalogVisible = useMemo(() => {
    return catalog.filter((e) => {
      if ((e.status ?? '').toLowerCase() !== 'active') return false
      if ((e.type ?? '').toLowerCase() !== 'anime') return false
      if (!e.scriptUrl.toLowerCase().startsWith('https://')) return false
      if (showNsfw ? !isNsfwEntry(e) : isNsfwEntry(e)) return false
      return true
    })
  }, [catalog, showNsfw])

  const normalizedQuery = useMemo(() => search.trim().toLowerCase(), [search])

  const sourceOrder = useMemo(
    () => installed.filter((m) => isNsfwEntry(m) === showNsfw),
    [installed, showNsfw]
  )
  const filteredInstalled = useMemo(() => {
    const base = sourceOrder.filter((m) => !enabledOnly || m.enabled)
    if (!normalizedQuery) return base
    return base.filter((m) => {
      const hay = [m.name, m.id, m.baseUrl ?? ''].filter(Boolean).join(' · ').toLowerCase()
      return hay.includes(normalizedQuery)
    })
  }, [enabledOnly, sourceOrder, normalizedQuery])

  const filteredCatalog = useMemo(() => {
    const base = catalogVisible.filter((e) => {
      const streamOk =
        streamTypeFilter === 'all' ||
        (e.streamType ?? '').toLowerCase().includes(streamTypeFilter.toLowerCase())
      const qualityOk =
        qualityFilter === 'all' ||
        (e.quality ?? '').toLowerCase().includes(qualityFilter.toLowerCase())
      return streamOk && qualityOk
    })
    if (!normalizedQuery) return base
    return base.filter((e) => {
      let host = ''
      try {
        host = e.baseUrl ? new URL(e.baseUrl).host : ''
      } catch {
        host = e.baseUrl ?? ''
      }
      const hay = [e.sourceName, e.id, host].filter(Boolean).join(' · ').toLowerCase()
      return hay.includes(normalizedQuery)
    })
  }, [catalogVisible, normalizedQuery, qualityFilter, streamTypeFilter])

  const streamTypeOptions = useMemo(() => {
    const values = new Set<string>()
    for (const entry of catalogVisible) {
      const value = entry.streamType?.trim()
      if (value) values.add(value)
    }
    return [...values].sort((a, b) => a.localeCompare(b))
  }, [catalogVisible])

  const qualityOptions = useMemo(() => {
    const values = new Set<string>()
    for (const entry of catalogVisible) {
      const value = entry.quality?.trim()
      if (value) values.add(value)
    }
    return [...values].sort((a, b) => a.localeCompare(b))
  }, [catalogVisible])

  const filterChips = useMemo(() => {
    const chips: Array<{ key: string; label: string; clear: () => void }> = []
    if (enabledOnly) {
      chips.push({
        key: 'enabled',
        label: 'Enabled only',
        clear: () => setEnabledOnly(false)
      })
    }
    if (streamTypeFilter !== 'all') {
      chips.push({
        key: 'stream',
        label: streamTypeFilter,
        clear: () => setStreamTypeFilter('all')
      })
    }
    if (qualityFilter !== 'all') {
      chips.push({
        key: 'quality',
        label: qualityFilter,
        clear: () => setQualityFilter('all')
      })
    }
    return chips
  }, [enabledOnly, qualityFilter, streamTypeFilter])

  function clearFilters() {
    setEnabledOnly(false)
    setStreamTypeFilter('all')
    setQualityFilter('all')
  }

  async function quickAddFromCatalog() {
    if (!native.installModule) return
    if (filteredCatalog.length !== 1) return
    setTab('browse')
    const entry = filteredCatalog[0]!
    if (window.confirm(`Install ${entry.sourceName} from the catalog?`)) await installEntry(entry)
  }

  async function testModule(id: string, name: string) {
    if (!native.testModule) {
      setStatus('Module testing needs the iOS app')
      return
    }
    if (showNsfw && isBlockedAdultText(testQuery)) {
      setStatus('Not tested. Try another title.')
      return
    }
    setBusyId(id)
    setError('')
    setStatus(`Testing ${name}…`)
    try {
      const result = await native.testModule({
        id,
        query: testQuery.trim() || undefined,
        ...(showNsfw ? {} : await testNames(testQuery.trim()))
      })
      setStatus(`${name}: ${result.message}`)
      await refreshInstalled()
    } catch (e) {
      setStatus(`${name}: ${e instanceof Error ? e.message : String(e)}`)
    } finally {
      setBusyId(null)
    }
  }

  async function toggle(id: string, enabled: boolean) {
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
    if (!native.reorderModules) return
    const ids = installed.map((m) => m.id)
    const idx = ids.indexOf(id)
    const current = sourceOrder.findIndex((m) => m.id === id)
    const adjacent = sourceOrder[current + dir]
    if (!adjacent) return
    const swap = ids.indexOf(adjacent.id)
    if (idx < 0 || swap < 0 || swap >= ids.length) return
    ;[ids[idx], ids[swap]] = [ids[swap], ids[idx]]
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

  async function installEntry(entry: ModuleCatalogEntry) {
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
      // Always re-list after install — don't trust a one-shot payload that can
      // blank the pane if Capacitor returns an unexpected shape.
      await refreshInstalled()
      setTab('installed')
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

  const enabledNsfwCount = useMemo(
    () => installed.filter((m) => m.enabled && isNsfwEntry(m)).length,
    [installed]
  )

  const brokenCatalogInstalls = useMemo(
    () =>
      installed.filter((m) => {
        const url = (m.scriptUrl || '').toLowerCase()
        return url.endsWith('.json') || url.includes('/index.json') || /\/index\.json(\?|$)/.test(url)
      }),
    [installed]
  )

  function looksLikeCatalogUrl(url: string): boolean {
    const lower = url.toLowerCase()
    return lower.endsWith('.json') || lower.includes('/index.json')
  }

  async function installCatalogEntries(entries: ModuleCatalogEntry[]) {
    if (!native.installModule) return
    const targets = entries.filter(
      (e) =>
        (e.status ?? '').toLowerCase() === 'active' &&
        (e.type ?? '').toLowerCase() === 'anime' &&
        e.scriptUrl.toLowerCase().startsWith('https://')
    )
    if (!targets.length) {
      setStatus('This catalog has no active adult sources.')
      return
    }
    let lastList = installed
    const failed: string[] = []
    for (const entry of targets) {
      setStatus(`Installing ${entry.sourceName}…`)
      try {
        if (isNsfwEntry(entry) && !showNsfw) {
          setError('NSFW modules belong on Adult → Modules.')
          continue
        }
        if (!isNsfwEntry(entry) && showNsfw) {
          continue
        }
        lastList = asModuleList(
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
        )
      } catch (e) {
        failed.push(
          `${entry.sourceName}: ${e instanceof Error ? e.message : String(e)}`
        )
      }
    }
    setInstalled(lastList)
    setTab('installed')
    if (failed.length) {
      setError(failed.join('\n'))
      setStatus(`Installed with ${failed.length} error(s)`)
    } else {
      setStatus(
        `Installed ${targets.map((t) => t.sourceName).join(', ')}.`
      )
    }
  }

  async function installCustom() {
    if (!native.installModuleFromUrl && !native.addExtraModuleCatalog) return
    const url = customUrl.trim()
    if (!url.toLowerCase().startsWith('https://')) {
      setError('URL must be https://')
      return
    }

    // Catalog index.json → Extra catalog (+ install entries), not a script module.
    if (looksLikeCatalogUrl(url)) {
      if (!native.addExtraModuleCatalog) {
        setError('Extra catalogs require the iOS app')
        return
      }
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
            name: customName.trim() || undefined,
            nsfw: showNsfw || undefined
          })
        )
      )
      setCustomUrl('')
      setCustomName('')
      setAddOpen(false)
      setTab('installed')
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


  async function addExtraCatalog(catalogUrl = extraCatalogUrl) {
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
      setExtraCatalogUrl('')
      setCustomUrl('')
      setCustomName('')
      setAddOpen(false)
      const ids = new Set(entries.map(entry => entry.id))
      setCatalog(current => [...current.filter(entry => !ids.has(entry.id)), ...entries])
      if (showNsfw) {
        await installCatalogEntries(entries.filter(isNsfwEntry))
      } else {
        setTab('browse')
        setStatus('Catalog added. Open Browse to install its sources.')
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setBusyId(null)
    }
  }

  async function removeExtraCatalog(url: string) {
    if (!native.removeExtraModuleCatalog) return
    setBusyId(url)
    setError('')
    try {
      setExtraCatalogs(await native.removeExtraModuleCatalog(url))
      if (native.browseModuleCatalog) {
        setCatalog(asCatalogList(await native.browseModuleCatalog()))
      }
      setStatus('Catalog removed')
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setBusyId(null)
    }
  }

  return (
    <>
      <Link
        href={showNsfw ? '/app/adult/settings/' : '/app/settings/'}
        className="inline-flex min-h-11 items-center gap-1 text-sm text-muted-foreground"
      >
        <ChevronLeft className="size-4" />
        {showNsfw ? 'Adult settings' : 'Settings'}
      </Link>
      <PageHeader
        title={showNsfw ? 'Adult modules' : 'Modules'}
        dense
        action={
          <Button
            variant="ghost"
            size="icon-lg"
            className="-mt-2 size-11"
            aria-label="Refresh modules"
            onClick={() => void loadAll()}
            disabled={loading}
          >
            <RefreshCw className={loading ? 'motion-safe:animate-spin' : undefined} />
          </Button>
        }
      />

      {bridge && !isApp ? (
        <p className="mb-3 text-sm text-muted-foreground">
          Install and test modules in the iOS app.
        </p>
      ) : null}

      {error ? (
        <p role="alert" className="mb-3 whitespace-pre-wrap text-sm text-destructive">{error}</p>
      ) : null}
      {status ? (
        <p role="status" className="mb-3 text-sm text-muted-foreground">{status}</p>
      ) : null}

      <div className="flex gap-2">
        <Input
          className="min-h-11"
          aria-label="Search sources"
          placeholder="Search sources"
          value={search}
          enterKeyHint="search"
          onChange={(e) => setSearch(e.target.value)}
          onKeyDown={(e) => {
            if (e.key !== 'Enter') return
            void quickAddFromCatalog()
          }}
        />
        <Button
          type="button"
          variant="outline"
          size="sm"
          className="relative min-h-11 shrink-0 gap-1.5"
          onClick={() => setFiltersOpen(true)}
          aria-label="Open filters"
        >
          <SlidersHorizontal className="size-3.5" />
          Filters
          {filterChips.length > 0 ? (
            <span className="flex size-4 items-center justify-center rounded-full bg-primary text-[10px] font-semibold text-primary-foreground">
              {filterChips.length}
            </span>
          ) : null}
        </Button>
      </div>
      {showNsfw && !loading ? (
        <p className="text-meta mt-2">
          {enabledNsfwCount > 0
            ? `${enabledNsfwCount} enabled for the Adult tab`
            : 'Enable a source, then choose it in Adult settings.'}
        </p>
      ) : null}

      {brokenCatalogInstalls.length > 0 ? (
        <p className="mt-2 text-xs text-destructive">
          {brokenCatalogInstalls.map((m) => m.name || m.id).join(', ')} looks like a catalog
          index, not a stream module. Remove it, paste the index.json under Extra catalog URL
          (or Add from URL), and install Hstream from Browse.
        </p>
      ) : null}

      {filterChips.length > 0 ? (
        <div className="mt-3 flex flex-wrap items-center gap-1.5">
          {filterChips.map((chip) => (
            <button
              key={chip.key}
              type="button"
              onClick={chip.clear}
              className="outline-none"
              aria-label={`Remove filter ${chip.label}`}
            >
              <Badge
                variant="outline"
                className="gap-1 rounded-full border-primary/30 bg-primary/10 px-2.5 py-1 text-[11px] text-foreground"
              >
                {chip.label}
                <X className="size-3 opacity-70" />
              </Badge>
            </button>
          ))}
          <button
            type="button"
            className="px-1 text-xs text-muted-foreground underline-offset-2 hover:text-foreground hover:underline"
            onClick={clearFilters}
          >
            Clear
          </button>
        </div>
      ) : null}

      <Tabs
        value={tab}
        onValueChange={(value) => setTab(value === 'health' || value === 'browse' ? value : 'installed')}
        className="mt-4"
      >
        <TabsList className={showNsfw ? "grid min-h-11 w-full grid-cols-2" : "grid min-h-11 w-full grid-cols-3"}>
          <TabsTrigger className="px-1" value="installed">
            Installed
          </TabsTrigger>
          <TabsTrigger className="px-1" value="browse">Browse</TabsTrigger>
          {!showNsfw && <TabsTrigger className="px-1" value="health">Health</TabsTrigger>}
        </TabsList>

        {!showNsfw && (
          <TabsContent value="health" className="mt-5">
            <h2 className="text-section">Playback checks</h2>
            <p className="mt-1 text-sm text-muted-foreground">
              Each source shows up to 20 recent checks on this device. A check passes when a video opens.
            </p>
            {!filteredInstalled.length && (
              <p className="mt-4 text-sm">{loading ? 'Loading…' : sourceOrder.length ? 'No matching sources.' : 'Install a source in Browse to start checking streams.'}</p>
            )}
            <ul className="mt-2 divide-y divide-border/60">
              {filteredInstalled.map(({ id, name, health, enabled }) => (
                <li key={id} className="py-4">
                  <div className="flex items-baseline justify-between gap-3">
                    <h3 className="min-w-0 break-words text-[15px] font-semibold">{name}{!enabled && ' · Off'}</h3>
                    {health && (
                      <span className="shrink-0 text-sm tabular-nums">
                        {health.successes} of {health.attempts} passed
                      </span>
                    )}
                  </div>
                  {health && (
                    <div aria-hidden="true" className="my-2 h-1 overflow-hidden rounded-full bg-muted">
                      <div className="h-full bg-primary" style={{ width: `${100 * health.successes / health.attempts}%` }} />
                    </div>
                  )}
                  <p className="mt-1 text-sm text-muted-foreground">
                    {health ? [
                      { ready: 'Last check passed', noMatch: 'No matching title', missing: 'Episode missing',
                        unavailable: 'Video didn’t open', empty: 'No stream returned', error: 'Source error' }[health.last],
                      health.height > 0 && `${health.height}p`,
                      health.incomplete && health.last !== 'missing' && 'Incomplete episode list'
                    ].filter(Boolean).join(' · ') : 'No checks yet'}
                  </p>
                </li>
              ))}
            </ul>
            {filteredInstalled.length > 0 && <p className="text-meta">Choose an episode or use Test in Installed to update these results.</p>}
          </TabsContent>
        )}

        <TabsContent value="installed" className="mt-4 space-y-2">
          {filteredInstalled.length > 0 ? <h2 className="text-section">Source order</h2> : null}
          {loading ? (
            <p className="text-sm text-muted-foreground">Loading modules…</p>
          ) : filteredInstalled.length === 0 ? (
            <p className="text-sm text-muted-foreground">
              {normalizedQuery || enabledOnly || (!showNsfw && installed.some(isNsfwEntry))
                ? 'No matching installed modules.'
                : 'Nothing installed yet. Switch to Browse to add a source.'}
            </p>
          ) : (
            <ul className="flex flex-col gap-2">
              {filteredInstalled.map((mod) => {
                const fullIndex = sourceOrder.findIndex((m) => m.id === mod.id)
                return (
                  <li
                    key={mod.id}
                    className="border-b border-border/60 py-2"
                  >
                    <div className="flex items-start justify-between gap-3">
                      <div className="min-w-0">
                        <div className="flex items-center gap-1.5">
                          <div className="truncate text-[15px] font-semibold">{mod.name}</div>
                          {isNsfwEntry(mod) ? (
                            <Badge variant="outline" className="shrink-0 text-[10px]">
                              NSFW
                            </Badge>
                          ) : null}
                        </div>
                        <div className="mt-0.5 truncate text-xs text-muted-foreground">
                          Priority {fullIndex + 1} · {mod.baseUrl || mod.id}
                        </div>
                      </div>
                      <div className="flex shrink-0 items-center gap-2">
                        <Switch
                          id={`mod-${mod.id}`}
                          aria-label={`Enable ${mod.name}`}
                          checked={mod.enabled}
                          disabled={busyId === mod.id}
                          onCheckedChange={(enabled) => void toggle(mod.id, enabled)}
                        />
                        <Label htmlFor={`mod-${mod.id}`} className="text-xs text-muted-foreground">
                          {mod.enabled ? 'On' : 'Off'}
                        </Label>
                      </div>
                    </div>
                    <div className="mt-1 flex items-center justify-between gap-2">
                      <Button
                        variant="outline"
                        size="sm"
                        className="min-h-11"
                        disabled={!isApp || busyId === mod.id}
                        onClick={() => void testModule(mod.id, mod.name)}
                      >
                        Test
                      </Button>
                      <div className="flex items-center gap-1">
                        <Button
                          variant="ghost"
                          size="sm"
                          className="size-11 p-0"
                          disabled={busyId === mod.id || fullIndex === 0}
                          aria-label={`Move ${mod.name} up`}
                          onClick={() => void move(mod.id, -1)}
                        >
                          <ChevronUp className="size-4" />
                        </Button>
                        <Button
                          variant="ghost"
                          size="sm"
                          className="size-11 p-0"
                          disabled={busyId === mod.id || fullIndex === sourceOrder.length - 1}
                          aria-label={`Move ${mod.name} down`}
                          onClick={() => void move(mod.id, 1)}
                        >
                          <ChevronDown className="size-4" />
                        </Button>
                        <Button
                          variant="ghost"
                          size="sm"
                          className="min-h-11 text-destructive"
                          disabled={busyId === mod.id}
                          onClick={() => {
                            if (window.confirm(`Remove ${mod.name} from installed sources?`)) void remove(mod.id)
                          }}
                        >
                          Remove
                        </Button>
                      </div>
                    </div>
                  </li>
                )
              })}
            </ul>
          )}
          <Button
            variant="outline"
            className="min-h-11 w-full"
            onClick={() => setTab('browse')}
          >
            Browse sources
          </Button>
        </TabsContent>

        <TabsContent value="browse" className="mt-5 space-y-5">
          <div className="rounded-xl border border-border/50 px-3 py-2">
            <button
              type="button"
              className="flex w-full items-center justify-between py-1 text-sm font-medium"
              aria-expanded={catalogUrlOpen}
              onClick={() => setCatalogUrlOpen((open) => !open)}
            >
              Extra catalog URL
              <ChevronDown
                className={`size-4 transition-transform ${catalogUrlOpen ? 'rotate-180' : ''}`}
              />
            </button>
            {catalogUrlOpen ? (
              <div className="mt-2 flex flex-col gap-2 pb-1">
                <p className="text-xs text-muted-foreground">
                  {showNsfw
                    ? 'Enter an HTTPS catalog URL to install its adult sources.'
                    : 'Enter an HTTPS index.json URL to add its sources to Browse.'}
                </p>
                {showNsfw && (
                  <Button
                    variant="outline"
                    disabled={!isApp || busyId === 'extra-catalog'}
                    onClick={() => void addExtraCatalog('https://saizen.vercel.app/modules/index.json')}
                  >
                    Install Saizen catalog
                  </Button>
                )}
                <Input
                  className="min-h-10"
                  placeholder="https://…/index.json"
                  value={extraCatalogUrl}
                  onChange={(e) => setExtraCatalogUrl(e.target.value)}
                />
                <Button
                  className="min-h-10"
                  disabled={!isApp || busyId === 'extra-catalog' || !extraCatalogUrl.trim()}
                  onClick={() => void addExtraCatalog()}
                >
                  {showNsfw ? 'Add catalog and install' : 'Add catalog'}
                </Button>
                {extraCatalogs.length > 0 ? (
                  <ul className="space-y-1.5 pt-1">
                    {extraCatalogs.map((c) => (
                      <li
                        key={c.url}
                        className="flex items-center justify-between gap-2 text-xs text-muted-foreground"
                      >
                        <span className="min-w-0 truncate">{c.url}</span>
                        <Button
                          variant="ghost"
                          size="sm"
                          className="h-8 shrink-0 text-destructive"
                          disabled={busyId === c.url}
                          onClick={() => {
                            if (window.confirm(`Remove catalog ${c.url}?`)) void removeExtraCatalog(c.url)
                          }}
                        >
                          Remove
                        </Button>
                      </li>
                    ))}
                  </ul>
                ) : null}
              </div>
            ) : null}
          </div>

          <div className="rounded-xl border border-border/50 px-3 py-2">
            <button
              type="button"
              className="flex w-full items-center justify-between py-1 text-sm font-medium"
              aria-expanded={addOpen}
              onClick={() => setAddOpen((open) => !open)}
            >
              Add from URL
              <ChevronDown className={`size-4 transition-transform ${addOpen ? 'rotate-180' : ''}`} />
            </button>
            {addOpen ? (
              <div className="mt-2 flex flex-col gap-2 pb-1">
                <Input
                  className="min-h-10"
                  placeholder="https://…/module.js or …/index.json"
                  value={customUrl}
                  onChange={(e) => setCustomUrl(e.target.value)}
                />
                <div className="flex gap-2">
                  <Input
                    className="min-h-10"
                    placeholder="Name (optional, scripts only)"
                    value={customName}
                    onChange={(e) => setCustomName(e.target.value)}
                  />
                  <Button
                    className="min-h-10 shrink-0"
                    disabled={!isApp || busyId === 'custom' || !customUrl.trim()}
                    onClick={() => void installCustom()}
                  >
                    Install
                  </Button>
                </div>
                <p className="text-xs text-muted-foreground">
                  Use a .js file for one module or index.json for a catalog.
                </p>
              </div>
            ) : null}
          </div>

          {loading ? (
            <p className="text-sm text-muted-foreground">Loading catalog…</p>
          ) : filteredCatalog.length === 0 ? (
            <p className="text-sm text-muted-foreground">
              {normalizedQuery || streamTypeFilter !== 'all' || qualityFilter !== 'all'
                ? 'No matching catalog modules.'
                : isApp
                  ? 'No active anime modules in catalog.'
                  : 'Catalog loads in the iOS app.'}
            </p>
          ) : (
            <ul className="flex flex-col gap-2">
              {filteredCatalog.map((entry) => {
                const already = installedIds.has(entry.id)
                return (
                  <li
                    key={entry.id}
                    className="flex items-center justify-between gap-3 rounded-xl border border-border/60 bg-card px-3 py-3"
                  >
                    <div className="min-w-0">
                      <div className="truncate text-sm font-semibold">{entry.sourceName}</div>
                      {entry.id.startsWith('backup-') && <p className="text-meta">Backup catalog · Community source</p>}
                      <div className="mt-1 flex flex-wrap gap-1.5">
                        {entry.streamType ? (
                          <Badge variant="outline">{entry.streamType}</Badge>
                        ) : null}
                        {entry.quality ? <Badge variant="outline">{entry.quality}</Badge> : null}
                        {isNsfwEntry(entry) ? (
                          <Badge variant="outline">NSFW</Badge>
                        ) : null}
                        {already ? <Badge variant="secondary">Installed</Badge> : null}
                      </div>
                    </div>
                    <Button
                      variant="outline"
                      size="sm"
                      className="min-h-11 shrink-0"
                      disabled={!isApp || busyId === entry.id}
                      onClick={() => void installEntry(entry)}
                    >
                      {already ? 'Reinstall' : 'Install'}
                    </Button>
                  </li>
                )
              })}
            </ul>
          )}
        </TabsContent>
      </Tabs>

      <Sheet open={filtersOpen} onOpenChange={setFiltersOpen}>
        <SheetContent side="bottom" className="max-h-[85dvh] overflow-y-auto rounded-t-2xl">
          <SheetHeader>
            <SheetTitle>Filters</SheetTitle>
            <SheetDescription>
              Enabled only applies to installed sources. Stream type and quality filter Browse.
            </SheetDescription>
          </SheetHeader>
          <div className="space-y-4 px-4 pb-[calc(1rem+var(--safe-bottom))]">
            <div className="flex items-center justify-between rounded-lg border border-border/50 px-3 py-2.5">
              <Label htmlFor="enabled-only" className="text-sm">
                Enabled only
              </Label>
              <Switch
                id="enabled-only"
                checked={enabledOnly}
                onCheckedChange={setEnabledOnly}
              />
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="stream-type" className="text-xs text-muted-foreground">
                Stream type
              </Label>
              <select
                id="stream-type"
                className={selectClass}
                style={selectChevron}
                value={streamTypeFilter}
                onChange={(e) => setStreamTypeFilter(e.target.value)}
              >
                <option value="all">Any</option>
                {streamTypeOptions.map((value) => (
                  <option key={value} value={value}>
                    {value}
                  </option>
                ))}
              </select>
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="quality" className="text-xs text-muted-foreground">
                Quality
              </Label>
              <select
                id="quality"
                className={selectClass}
                style={selectChevron}
                value={qualityFilter}
                onChange={(e) => setQualityFilter(e.target.value)}
              >
                <option value="all">Any</option>
                {qualityOptions.map((value) => (
                  <option key={value} value={value}>
                    {value}
                  </option>
                ))}
              </select>
            </div>

            <div className="space-y-1.5">
              <Label htmlFor="test-query" className="text-xs text-muted-foreground">
                Test title
              </Label>
              <p className="text-meta">Only used when you test a source.</p>
              <Input
                id="test-query"
                className="min-h-11"
                placeholder={showNsfw ? 'Overflow' : "Frieren: Beyond Journey's End"}
                value={testQuery}
                onChange={(e) => setTestQuery(e.target.value)}
              />
            </div>

            <div className="flex gap-2 pt-1">
              <Button variant="outline" className="min-h-11 flex-1" onClick={clearFilters}>
                Reset
              </Button>
              <Button className="min-h-11 flex-1" onClick={() => setFiltersOpen(false)}>
                Done
              </Button>
            </div>
          </div>
        </SheetContent>
      </Sheet>
    </>
  )
}
