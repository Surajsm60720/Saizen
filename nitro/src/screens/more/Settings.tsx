import { useMemo } from 'react'
import { useAdultMode, useAppearance, useAuthStatus, useIncognitoMode, useWatchSettings } from '@/lib/app/hooks'
import { setWatchSettings } from '@/lib/watch/settings'
import { useDownloadStore } from '@/lib/downloads/store'
import { activeJobs } from '@/lib/downloads/view'
import { setIncognitoMode } from '@/lib/privacy/incognito'
import { appearanceTokens } from '@/lib/theme/appearance'
import { APP_VERSION_LABEL } from '@/lib/version'
import { useNav } from '@/nav/routes'
import { Row, Screen, Section, ToggleRow, View, confirm } from '@/ui'

export function Settings() {
  const nav = useNav()
  const incognito = useIncognitoMode()
  const adult = useAdultMode()
  const auth = useAuthStatus()
  const appearance = useAppearance()
  const watch = useWatchSettings()
  const { jobs } = useDownloadStore()
  const downloading = useMemo(() => activeJobs(jobs, incognito, adult).length, [jobs, incognito, adult])
  const accounts = [auth.anilist && 'AniList', auth.mal && 'MAL'].filter(Boolean).join(' · ') || 'Signed out'
  const accent = appearanceTokens(appearance).accentHex

  const setIncognito = async (on: boolean) => {
    if (!on && !await confirm('Leave Incognito?', 'This session’s watch progress will be cleared. Downloads stay on this iPhone.',
      { confirmTitle: 'Leave' })) return
    setIncognitoMode(on)
  }

  return (
    <Screen title="Settings" largeTitle={false}>
      <View layout={{ height: 12 }} />
      <Section>
        <Row title="Accounts & sync" symbol="person.crop.circle.fill" symbolBackground="#3b82f6" value={auth.ready ? accounts : undefined} chevron
          onPress={() => nav.push('Accounts')} />
      </Section>
      <Section header="Watch history" footer={incognito ? 'Watch history and list updates are paused. Progress is kept for this session only.' :
        'Incognito pauses watch history and list updates.'}>
        <ToggleRow title="Continue Watching" subtitle="Show on Home" value={watch.continueWatchingEnabled}
          onValueChange={continueWatchingEnabled => setWatchSettings({ continueWatchingEnabled })} />
        <ToggleRow title="Incognito" value={incognito} onValueChange={on => void setIncognito(on)} />
      </Section>
      <Section header="Library">
        <Row title="Downloads" symbol="arrow.down.circle.fill" symbolBackground="#30a46c"
          value={downloading ? `${downloading} active` : undefined} chevron onPress={() => nav.push('Downloads')} />
        <Row title="Modules" symbol="shippingbox.fill" symbolBackground="#c9822b" chevron onPress={() => nav.push('Modules', undefined)} />
      </Section>
      <Section header="Preferences">
        <Row title="Appearance" symbol="paintpalette.fill" symbolBackground="#8e5bd6" chevron onPress={() => nav.push('Appearance')}
          trailing={<View layout={{ width: 16, height: 16 }} style={{ background: accent, cornerRadius: 8 }} />} />
        <Row title="Playback & progress" symbol="play.rectangle.fill" symbolBackground="#e5484d" chevron
          onPress={() => nav.push('PlaybackSettings')} />
        <Row title="Adult content" symbol="flame.fill" symbolBackground="#b4456e" value={adult ? 'On' : 'Off'} chevron
          onPress={() => nav.push('AdultSettings')} />
      </Section>
      <Section header="About">
        <Row title="Changelog" symbol="clock.arrow.circlepath" symbolBackground="#636366" chevron onPress={() => nav.push('Changelog')} />
        <Row title="Version" value={APP_VERSION_LABEL} />
      </Section>
    </Screen>
  )
}
