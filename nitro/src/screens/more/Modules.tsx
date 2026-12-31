import { memo, useEffect, useState } from 'react'
import type { InstalledModule, ModuleCatalogEntry } from '@saizen/shared'
import { catalogDetail, catalogHealthLabel, installedHealthLabel, type ModulesScope } from '@/lib/app/modules'
import { isCatalogUrl, useModules } from '@/lib/app/useModules'
import { useNav, useParams, useSheetPayload } from '@/nav/routes'
import { SplitRow } from '../SplitRow'
import {
  Button, Chip, ChipRow, EmptyState, FieldRow, PickerRow, Row, Screen, SearchField, Section,
  SegmentedControl, SheetScreen, Spinner, Switch, Text, ToggleRow, View, alert, confirm, toast, useTheme,
} from '@/ui'
import { useModuleFilters, resetModuleFilters, setModuleFilters } from '@/lib/app/moduleFilters'

type Modules = ReturnType<typeof useModules>
type Tab = 'Installed' | 'Browse' | 'Catalogs'
const TABS: Tab[] = ['Installed', 'Browse', 'Catalogs']
const ANY = { value: 'all', label: 'Any' }

/** Third-party code runs on the phone, so every install names where the script comes from. */
export async function confirmInstall(entries: Array<{ name: string; scriptUrl: string }>, update = false): Promise<boolean> {
  if (!entries.length) return false
  const verb = update ? 'Update' : 'Install'
  const title = entries.length === 1 ? `${verb} ${entries[0]!.name}?` : `${verb} ${entries.length} sources?`
  const list = entries.map(entry => entries.length === 1 ? entry.scriptUrl : `${entry.name}\n${entry.scriptUrl}`).join('\n\n')
  const message = `Saizen will download and run ${entries.length === 1 ? 'this script' : 'these scripts'}:\n\n${list}\n\nOnly install sources you trust.`
  return confirm(title, message, { confirmTitle: verb })
}

function reportInstall(outcome: Awaited<ReturnType<Modules['installEntries']>>, update = false) {
  if (!outcome) return
  const done = outcome.installed.length
  if (done && !outcome.failed.length) {
    toast(done === 1 ? `${update ? 'Updated' : 'Installed'} ${outcome.installed[0]}` : `Installed ${done} sources`)
    return
  }
  if (outcome.failed.length) {
    const lines = outcome.failed.map(item => `${item.name}: ${item.reason}`).join('\n')
    void alert(done ? `Installed ${done} of ${done + outcome.failed.length}` : 'Couldn’t install', lines)
  }
}

export function ModuleAdd() {
  const nav = useNav()
  const { scope, data } = useSheetPayload<{ scope: ModulesScope; data: Pick<Modules, 'installFromUrl' | 'installEntries'> }>()
  const [input, setInput] = useState('')
  const [name, setName] = useState('')
  const url = input.trim()
  const valid = /^https:\/\/[^\s/]+\.[^\s]+/i.test(url)
  const catalog = valid && isCatalogUrl(url)
  const add = async () => {
    if (!valid) return
    if (!catalog && !await confirmInstall([{ name: name.trim() || 'this source', scriptUrl: url }])) return
    nav.goBack()
    const result = await data.installFromUrl(url, name)
    if (result === 'module') toast('Source installed')
    if (result === 'catalog') toast('Catalog added')
    if (result === 'catalog' && scope === 'nsfw') toast('Open Browse to install its sources')
  }
  return (
    <SheetScreen title="Add from address" onClose={() => nav.goBack()} confirmTitle={catalog ? 'Add' : 'Install'}
      confirmDisabled={!valid} onConfirm={() => void add()}>
      <Section header="Address" footer="Use a .js address for one source, or a .json address to add a catalog of sources.">
        <FieldRow keyboard="url" align="left" placeholder="https://…/source.js" value={input} onChange={setInput} onSubmit={() => void add()} />
      </Section>
      {!catalog && (
        <Section header="Name" footer="Optional. Shown in your list of sources.">
          <FieldRow align="left" placeholder="Source name" value={name} onChange={setName} />
        </Section>
      )}
    </SheetScreen>
  )
}

export function ModuleFilters() {
  const nav = useNav()
  const { scope, languages, streamTypes, qualities } = useSheetPayload<{
    scope: ModulesScope; languages: string[]; streamTypes: string[]; qualities: string[]
  }>()
  const filters = useModuleFilters(scope)
  const set = (patch: Parameters<typeof setModuleFilters>[1]) => setModuleFilters(scope, patch)
  return (
    <SheetScreen title="Filters" onClose={() => nav.goBack()} onConfirm={() => nav.goBack()}>
      <Section header="Installed">
        <ToggleRow title="Turned on only" value={filters.enabledOnly} onValueChange={enabledOnly => set({ enabledOnly })} />
      </Section>
      <Section header="Browse" footer="“Working today” means the source passed the catalog’s daily check.">
        <PickerRow title="Language" value={filters.language} onChange={language => set({ language })}
          options={[ANY, ...languages.map(value => ({ value, label: value }))]} />
        <PickerRow title="Stream type" value={filters.streamType} onChange={streamType => set({ streamType })}
          options={[ANY, ...streamTypes.map(value => ({ value, label: value }))]} />
        <PickerRow title="Quality" value={filters.quality} onChange={quality => set({ quality })}
          options={[ANY, ...qualities.map(value => ({ value, label: value }))]} />
        <ToggleRow title="Working today only" value={filters.workingOnly} onValueChange={workingOnly => set({ workingOnly })} />
      </Section>
      <Section>
        <Row title="Reset filters" tone="destructive" onPress={() => resetModuleFilters(scope)} />
      </Section>
    </SheetScreen>
  )
}

const InstalledRow = memo(function InstalledRow({ module, index, first, count, canUpdate, busy, running, onToggle, onAction }: {
  module: InstalledModule
  index: number
  first: boolean
  count: number
  canUpdate: boolean
  busy: boolean
  running: boolean
  onToggle: (module: InstalledModule, on: boolean) => void
  onAction: (module: InstalledModule, action: string) => void
}) {
  const items = [
    { id: 'test', title: 'Test source', symbol: 'waveform.path.ecg' },
    { id: 'up', title: 'Move up', symbol: 'arrow.up', disabled: index === 0 },
    { id: 'down', title: 'Move down', symbol: 'arrow.down', disabled: index === count - 1 },
    ...(canUpdate ? [{ id: 'update', title: 'Update', symbol: 'arrow.down.circle' }] : []),
    { id: 'remove', title: 'Remove', symbol: 'trash', destructive: true },
  ]
  const subtitle = `${index + 1}. ${module.enabled ? installedHealthLabel(module.health) : 'Turned off'}`
  return (
    <SplitRow first={first} title={module.name} subtitle={subtitle} disabled={busy} menu={items} onMenuSelect={id => onAction(module, id)}
      accessibilityLabel={`${module.name}, ${subtitle}, actions`}
      accessory={<View layout={{ paddingRight: 8 }}>{running ? <Spinner /> : <Switch value={module.enabled} disabled={busy}
        accessibilityLabel={`Use ${module.name}`} onValueChange={on => onToggle(module, on)} />}</View>} />
  )
})

const CatalogRow = memo(function CatalogRow({ entry, installed, selecting, selected, busy, running, onPress }: {
  entry: ModuleCatalogEntry
  installed: boolean
  selecting: boolean
  selected: boolean
  busy: boolean
  running: boolean
  onPress: (entry: ModuleCatalogEntry) => void
}) {
  const subtitle = [catalogDetail(entry), catalogHealthLabel(entry.health)].filter(Boolean).join(' · ')
  return (
    <Row title={entry.sourceName} subtitle={subtitle || undefined} disabled={busy || (selecting && installed)}
      value={running ? undefined : installed ? 'Installed' : selecting ? undefined : 'Install'}
      checked={selecting && selected} trailing={running ? <Spinner /> : undefined}
      onPress={() => onPress(entry)} />
  )
})

export function Modules() {
  const nav = useNav()
  const adult = useParams<'Modules'>()?.adult === true
  const scope: ModulesScope = adult ? 'nsfw' : 'sfw'
  const data = useModules(scope)
  const [tab, setTab] = useState<Tab>('Installed')
  const [selecting, setSelecting] = useState(false)
  const [selected, setSelected] = useState<string[]>([])
  const [catalogInput, setCatalogInput] = useState('')
  const busy = data.busyId !== null
  const theme = useTheme()

  useEffect(() => {
    if (!data.error) return
    void alert('Something went wrong', data.error).then(data.clearError)
  }, [data.error])

  useEffect(() => {
    if (data.loaded && data.installed.length === 0 && tab === 'Installed') setTab('Browse')
    // Only on first load: a new person lands on Browse.
  }, [data.loaded])

  const openFilters = () => nav.push('ModuleFilters', {
    payload: { scope, languages: data.languageOptions, streamTypes: data.streamTypeOptions, qualities: data.qualityOptions },
  })

  const onToggle = (module: InstalledModule, on: boolean) => void data.toggle(module.id, on)

  const onAction = async (module: InstalledModule, action: string) => {
    if (action === 'up' || action === 'down') await data.move(module.id, action === 'up' ? -1 : 1)
    if (action === 'test') {
      const result = await data.testModule(module.id)
      if (result) await alert(`${module.name}: ${result.title}`, result.message)
    }
    if (action === 'update') {
      const entry = data.catalogById.get(module.id)
      if (entry && await confirmInstall([{ name: entry.sourceName, scriptUrl: entry.scriptUrl }], true)) {
        reportInstall(await data.installEntries([entry]), true)
      }
    }
    if (action === 'remove' && await confirm(`Remove ${module.name}?`, 'You can install it again from Browse.',
      { confirmTitle: 'Remove', destructive: true })) {
      if (await data.remove(module.id)) toast(`Removed ${module.name}`)
    }
  }

  const onCatalogPress = async (entry: ModuleCatalogEntry) => {
    const installed = data.installedIds.has(entry.id)
    if (selecting) {
      if (installed) return
      setSelected(current => current.includes(entry.id) ? current.filter(id => id !== entry.id) : [...current, entry.id])
      return
    }
    if (!await confirmInstall([{ name: entry.sourceName, scriptUrl: entry.scriptUrl }], installed)) return
    reportInstall(await data.installEntries([entry]), installed)
  }

  const installSelected = async () => {
    const entries = selected.map(id => data.catalogById.get(id)).filter((entry): entry is ModuleCatalogEntry => Boolean(entry))
    if (!await confirmInstall(entries.map(entry => ({ name: entry.sourceName, scriptUrl: entry.scriptUrl })))) return
    setSelecting(false)
    setSelected([])
    reportInstall(await data.installEntries(entries))
  }

  const addCatalog = async () => {
    const url = catalogInput.trim()
    if (!/^https:\/\/\S+/i.test(url)) {
      await alert('Check the address', 'Catalog addresses start with https://')
      return
    }
    const entries = await data.addExtraCatalog(url)
    if (!entries) return
    setCatalogInput('')
    if (!entries.length) {
      toast('Catalog added')
      return
    }
    const fresh = entries.filter(entry => !data.installedIds.has(entry.id))
    if (adult && fresh.length) {
      if (await confirmInstall(fresh.map(entry => ({ name: entry.sourceName, scriptUrl: entry.scriptUrl })))) {
        reportInstall(await data.installEntries(fresh))
      } else toast('Catalog added. Its sources are in Browse.')
    } else toast(`Catalog added with ${entries.length} source${entries.length === 1 ? '' : 's'}`)
  }

  const removeCatalog = async (url: string, label: string) => {
    if (!await confirm('Remove this catalog?', `${label}\nInstalled sources stay installed.`, { confirmTitle: 'Remove', destructive: true })) return
    if (await data.removeExtraCatalog(url)) toast('Catalog removed')
  }

  const filtersOn = data.chips.length > 0
  const rightButtons = [
    { id: 'filter', symbol: filtersOn ? 'line.3.horizontal.decrease.circle.fill' : 'line.3.horizontal.decrease.circle', accessibilityLabel: filtersOn ? 'Filters, on' : 'Filters' },
    ...(tab === 'Browse' ? [{ id: 'select', title: selecting ? 'Cancel' : 'Select', accessibilityLabel: selecting ? 'Stop selecting' : 'Select sources to install' }] : []),
  ]
  const selectedCount = selected.length

  return (
    <Screen title={adult ? 'Adult modules' : 'Modules'} largeTitle={false} onRefresh={() => void data.loadAll()} refreshing={data.loading && data.loaded}
      rightButtons={rightButtons}
      onButtonPress={id => {
        if (id === 'filter') openFilters()
        if (id === 'select') {
          setSelecting(!selecting)
          setSelected([])
        }
      }}
      overlay={selecting && selectedCount > 0 ? (
        <View layout={{ alignSelf: 'stretch', marginHorizontal: 16 }}>
          <Button title={`Install ${selectedCount} source${selectedCount === 1 ? '' : 's'}`} variant="primary"
            disabled={busy} onPress={() => void installSelected()} />
        </View>
      ) : undefined}>
      <SearchField value={data.search} onChange={data.setSearch} onCancel={() => data.setSearch('')} placeholder="Search sources" />
      <View layout={{ marginHorizontal: 16, marginBottom: 14 }}>
        <SegmentedControl options={TABS} value={tab} onChange={value => {
          setTab(value as Tab)
          setSelecting(false)
          setSelected([])
        }} />
      </View>
      {filtersOn && (
        <ChipRow>
          {data.chips.map(chip => <Chip key={chip.key} title={chip.label} selected onPress={() => data.removeChip(chip.key)} />)}
          <Chip title="Clear filters" clear onPress={data.clearFilters} />
        </ChipRow>
      )}
      {!data.loaded ? <View layout={{ paddingVertical: 40 }}><Spinner /></View> : (
        <>
          {tab === 'Installed' && <InstalledTab data={data} adult={adult} onToggle={onToggle} onAction={(m, a) => void onAction(m, a)}
            onBrowse={() => setTab('Browse')} />}
          {tab === 'Browse' && <BrowseTab data={data} adult={adult} selecting={selecting} selected={selected}
            onPress={entry => void onCatalogPress(entry)} />}
          {tab === 'Catalogs' && (
            <>
              <Section header="Add a catalog" footer={adult ?
                'A catalog is a list of sources at an https address ending in .json. You’ll be asked before any source is installed.' :
                'A catalog is a list of sources at an https address ending in .json. Its sources appear in Browse.'}>
                <FieldRow keyboard="url" align="left" placeholder="https://…/index.json" value={catalogInput} onChange={setCatalogInput}
                  onSubmit={() => void addCatalog()} />
                <Row title={data.busyId === 'extra-catalog' ? 'Adding…' : 'Add catalog'} tone="accent"
                  disabled={busy || !catalogInput.trim()} onPress={() => void addCatalog()}
                  trailing={data.busyId === 'extra-catalog' ? <Spinner /> : undefined} />
              </Section>
              <Section>
                <Row title="Install from an address" symbol="link" chevron disabled={busy}
                  onPress={() => nav.push('ModuleAdd', { payload: { scope, data: { installFromUrl: data.installFromUrl, installEntries: data.installEntries } } })} />
              </Section>
              {data.extraCatalogs.length > 0 ? (
                <Section header="Your catalogs" footer="Tap a catalog to remove it.">
                  {data.extraCatalogs.map(item => {
                    const label = item.label?.trim() || hostLabel(item.url)
                    return <Row key={item.url} title={label} subtitle={item.url} subtitleLines={1} disabled={busy}
                      trailing={data.busyId === item.url ? <Spinner /> : undefined}
                      menu={[{ id: 'remove', title: 'Remove catalog', symbol: 'trash', destructive: true }]}
                      onMenuSelect={() => void removeCatalog(item.url, label)} />
                  })}
                </Section>
              ) : (
                <Text variant="footnote" color={theme.text2} layout={{ marginHorizontal: 32 }}>You haven’t added any catalogs. The built-in catalog is always in Browse.</Text>
              )}
            </>
          )}
        </>
      )}
      {selecting && <View layout={{ height: 72 }} />}
    </Screen>
  )
}

function hostLabel(url: string): string {
  try {
    return new URL(url).host
  } catch {
    return url
  }
}

function InstalledTab({ data, adult, onToggle, onAction, onBrowse }: {
  data: Modules
  adult: boolean
  onToggle: (module: InstalledModule, on: boolean) => void
  onAction: (module: InstalledModule, action: string) => void
  onBrowse: () => void
}) {
  const list = data.filteredInstalled
  if (!list.length) {
    const none = data.installed.length === 0
    return (
      <EmptyState symbol="puzzlepiece.extension" title={none ? 'Nothing installed yet' : 'No matching sources'}
        message={none ? 'Sources find episodes to watch. Add one from Browse.' : 'Try another name or clear the filters.'}
        action={none ? <Button title="Browse sources" variant="tinted" onPress={onBrowse} /> :
          <Button title="Clear filters" variant="tinted" onPress={() => { data.clearFilters(); data.setSearch('') }} />} />
    )
  }
  const order = data.installed.map(module => module.id)
  return (
    <>
      <Section header="Source order" footer={adult ? 'Turn on a source, then choose it in Adult settings. Tap a source to test, move or remove it.' :
        'Saizen tries sources from top to bottom. Tap a source to test, move, update or remove it.'}>
        {list.map((module, i) => (
          <InstalledRow key={module.id} module={module} first={i === 0} index={order.indexOf(module.id)} count={order.length}
            canUpdate={data.catalogById.has(module.id)} busy={data.busyId !== null} running={data.busyId === module.id}
            onToggle={onToggle} onAction={onAction} />
        ))}
      </Section>
      <Section header="Test title" footer="Testing a source searches for this title and tries to open a video.">
        <FieldRow align="left" placeholder="Title to search" value={data.filters.testQuery}
          onChange={testQuery => data.setFilters({ testQuery })} />
      </Section>
    </>
  )
}

function BrowseTab({ data, adult, selecting, selected, onPress }: {
  data: Modules
  adult: boolean
  selecting: boolean
  selected: string[]
  onPress: (entry: ModuleCatalogEntry) => void
}) {
  const list = data.filteredCatalog
  if (!list.length) {
    if (data.catalogError && data.catalog.length === 0) {
      return <EmptyState symbol="wifi.exclamationmark" title="Couldn’t load sources" message="Check your connection and try again."
        action={<Button title="Try again" variant="tinted" onPress={() => void data.loadAll()} />} />
    }
    const filtered = data.chips.length > 0 || data.search.trim().length > 0
    return <EmptyState symbol="magnifyingglass" title={filtered ? 'No matching sources' : 'No sources yet'}
      message={filtered ? 'Try another name or clear the filters.' : adult ? 'Add a catalog to see adult sources.' : 'Pull down to check again.'}
      action={filtered ? <Button title="Clear filters" variant="tinted" onPress={() => { data.clearFilters(); data.setSearch('') }} /> : undefined} />
  }
  const selectedSet = new Set(selected)
  return (
    <Section header={`${list.length} source${list.length === 1 ? '' : 's'}`}
      footer={selecting ? 'Choose the sources to install, then tap Install.' : 'English sources that worked today are listed first. Tap a source to install it.'}>
      {list.map(entry => (
        <CatalogRow key={entry.id} entry={entry} installed={data.installedIds.has(entry.id)} selecting={selecting}
          selected={selectedSet.has(entry.id)} busy={data.busyId !== null} running={data.busyId === entry.id || (data.busyId === 'batch' && selectedSet.has(entry.id))}
          onPress={onPress} />
      ))}
    </Section>
  )
}
