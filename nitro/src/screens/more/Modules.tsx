import { useState } from 'react'
import { useModules } from '@/lib/app/useModules'
import { useNav, useParams, useSheetPayload } from '@/nav/routes'
import {
  Button, EmptyState, FieldRow, Row, Screen, SearchField, Section, SegmentedControl,
  SheetScreen, Spinner, Text, ToggleRow, confirm,
} from '@/ui'

export function ModuleAdd() {
  const nav = useNav()
  const { install } = useSheetPayload<{ install: (url: string) => void }>()
  const [input, setInput] = useState('')
  const url = input.trim()
  return (
    <SheetScreen title="Add source" onClose={() => nav.goBack()} confirmTitle="Add"
      confirmDisabled={!/^https:\/\/[^\s/]+/i.test(url)} onConfirm={async () => {
        if (await confirm('Add this source?', 'Only run scripts you trust.\n' + url, { confirmTitle: 'Add' })) {
          nav.goBack()
          install(url)
        }
      }}>
      <Section header="Module or catalog URL" footer="Use an HTTPS link to a module script or a JSON catalog.">
        <FieldRow keyboard="url" placeholder="https://" value={input} onChange={setInput} />
      </Section>
    </SheetScreen>
  )
}

export function Modules() {
  const nav = useNav()
  const adult = useParams<'Modules'>()?.adult === true
  const data = useModules(adult ? 'nsfw' : 'sfw')
  const [tab, setTab] = useState('Browse')
  const installed = new Set(data.installed.map(item => item.id))
  return (
    <Screen title={adult ? 'Adult modules' : 'Modules'} largeTitle={false} onRefresh={data.loadAll} refreshing={data.loading}>
      <SearchField value={data.search} onChange={data.setSearch} placeholder="Search sources" />
      <SegmentedControl options={['Installed', 'Browse']} value={tab} onChange={setTab} />
      <Section>
        <Row title="Add source" symbol="plus" disabled={Boolean(data.busyId)}
          onPress={() => nav.push('ModuleAdd', { payload: { install: data.installFromUrl } })} />
      </Section>
      {data.loading && <Spinner />}
      {Boolean(data.status || data.error) && (
        <Text variant="subhead" layout={{ marginHorizontal: 16, marginBottom: 16 }}>{data.error || data.status}</Text>
      )}
      {tab === 'Installed' ? (
        <>
          {data.filteredInstalled.map(item => (
            <Section key={item.id}>
              <ToggleRow title={item.name} value={item.enabled} disabled={Boolean(data.busyId)}
                onValueChange={value => void data.toggle(item.id, value)} />
              <Row title="Remove" tone="destructive" disabled={Boolean(data.busyId)} onPress={async () => {
                if (await confirm('Remove ' + item.name + '?', 'You can install it again from Browse.',
                  { confirmTitle: 'Remove', destructive: true })) await data.remove(item.id)
              }} />
            </Section>
          ))}
          {!data.loading && data.filteredInstalled.length === 0 && (
            <EmptyState symbol="puzzlepiece.extension" title="No installed sources" message="Choose a source in Browse."
              action={<Button title="Browse" onPress={() => setTab('Browse')} />} />
          )}
        </>
      ) : (
        <>
          {data.filteredCatalog.map(entry => (
            <Row key={entry.id} title={entry.sourceName} subtitle={[entry.streamType, entry.quality].filter(Boolean).join(' · ')}
              value={data.busyId === entry.id ? 'Installing…' : installed.has(entry.id) ? 'Update' : 'Install'}
              disabled={Boolean(data.busyId)} onPress={async () => {
                const action = installed.has(entry.id) ? 'Update' : 'Install'
                if (await confirm(action + ' ' + entry.sourceName + '?', 'Only run scripts you trust.\n' + entry.scriptUrl,
                  { confirmTitle: action })) await data.installEntry(entry)
              }} />
          ))}
          {!data.loading && !data.filteredCatalog.length && (
            <EmptyState symbol="wifi.exclamationmark" title="No sources found" message="Check your search or try again."
              action={<Button title="Retry" onPress={data.loadAll} />} />
          )}
        </>
      )}
    </Screen>
  )
}
