import { useIncognitoMode, useWatchSettings } from '@/lib/app/hooks'
import { setIncognitoMode } from '@/lib/privacy/incognito'
import { APP_VERSION_LABEL } from '@/lib/version'
import { setWatchSettings } from '@/lib/watch/settings'
import { useNav } from '@/nav/routes'
import { Row, Screen, Section, ToggleRow } from '@/ui'

export function Settings() {
  const nav = useNav()
  const watch = useWatchSettings()
  const incognito = useIncognitoMode()
  return (
    <Screen title="Settings" largeTitle={false}>
      <Section header="Sources">
        <Row title="Modules" symbol="puzzlepiece.extension" onPress={() => nav.push('Modules')} />
      </Section>
      <Section header="Playback">
        <ToggleRow title="Autoplay next episode" value={watch.autoplayNext}
          onValueChange={autoplayNext => setWatchSettings({ autoplayNext })} />
        <ToggleRow title="Skip openings and endings" value={watch.autoSkipOpEd}
          onValueChange={autoSkipOpEd => setWatchSettings({ autoSkipOpEd })} />
        <ToggleRow title="Low data mode" value={watch.lowData}
          onValueChange={lowData => setWatchSettings({ lowData })} />
      </Section>
      <Section header="Watch history" footer="Incognito keeps watch progress for this session only.">
        <ToggleRow title="Continue Watching" value={watch.continueWatchingEnabled}
          onValueChange={continueWatchingEnabled => setWatchSettings({ continueWatchingEnabled })} />
        <ToggleRow title="Incognito" value={incognito} onValueChange={setIncognitoMode} />
      </Section>
      <Section>
        <Row title="Saizen" value={APP_VERSION_LABEL} />
      </Section>
    </Screen>
  )
}
