import { useEffect, useState } from 'react'
import type { InstalledModule } from '@saizen/shared'
import { useAdultMode, useIncognitoMode } from '@/lib/app/hooks'
import { getNative } from '@/lib/native'
import { whenBridgeReady } from '@/lib/native/ready'
import { getAdultPrimaryModuleId, setAdultMode, setAdultPrimaryModuleId, subscribeAdultMode } from '@/lib/privacy/adult'
import { useNav } from '@/nav/routes'
import { Row, Screen, Section, Spinner, ToggleRow, View, confirm } from '@/ui'

export function AdultSettings() {
  const nav = useNav()
  const on = useAdultMode()
  const incognito = useIncognitoMode()
  const [sources, setSources] = useState<InstalledModule[] | null>(null)
  const [primary, setPrimary] = useState(getAdultPrimaryModuleId)

  useEffect(() => subscribeAdultMode(() => setPrimary(getAdultPrimaryModuleId())), [])

  useEffect(() => {
    let active = true
    const load = () => void whenBridgeReady().then(() => getNative().listModules?.()).then(modules => {
      if (!active) return
      const list = (Array.isArray(modules) ? modules : []).filter(module => module.nsfw)
      setSources(list)
      // Keeps the Adult tab on a source that is still turned on.
      const enabled = list.filter(module => module.enabled)
      const current = getAdultPrimaryModuleId()
      if (!enabled.some(module => module.id === current)) setAdultPrimaryModuleId(enabled[0]?.id ?? null)
    }).catch(() => { if (active) setSources(known => known ?? []) })
    load()
    // Sources can change in Adult modules, which opens from here.
    const stop = nav.addListener('focus', load)
    return () => { active = false; stop() }
  }, [nav])

  const ready = (sources ?? []).filter(module => module.enabled)

  const toggle = async (next: boolean) => {
    if (!next && incognito && !await confirm('Turn off Adult Mode?',
      'Incognito turns off too, so watch history and list updates start again. Downloads stay on this iPhone.', { confirmTitle: 'Turn off' })) return
    setAdultMode(next)
  }

  return (
    <Screen title="Adult content" largeTitle={false}>
      <View layout={{ height: 12 }} />
      <Section footer={on ? 'Adult titles have their own tab and search. They never appear in Home, Search or your lists.' :
        'Adds an Adult tab with its own sources. Incognito turns on the first time.'}>
        <ToggleRow title="Adult Mode" value={on} onValueChange={next => void toggle(next)} />
      </Section>
      {on && <>
        <Section header="Source" footer={ready.length ? 'The Adult tab and its search use this source.' : undefined}>
          {sources === null ? <Row title="Loading sources…" trailing={<Spinner />} /> :
            ready.length === 0 ? <Row title={sources.length ? 'All your sources are turned off' : 'No sources yet'}
              subtitle={sources.length ? 'Turn one on in Adult modules.' : 'Install one in Adult modules.'} /> :
            ready.map(module => <Row key={module.id} title={module.name} checked={module.id === primary}
              onPress={() => setAdultPrimaryModuleId(module.id)} />)}
        </Section>
        <Section>
          <Row title="Adult modules" subtitle="Install, test and turn on sources" symbol="shippingbox.fill" symbolBackground="#c9822b" chevron
            onPress={() => nav.push('Modules', { adult: true })} />
        </Section>
      </>}
    </Screen>
  )
}
