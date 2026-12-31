import type { DownloadQuality } from '@saizen/shared'
import { useDownloadSettings, useWatchSettings } from '@/lib/app/hooks'
import { setDownloadSettings } from '@/lib/downloads/settings'
import { setWatchSettings } from '@/lib/watch/settings'
import { PickerRow, Screen, Section, SliderRow, ToggleRow, View } from '@/ui'

const QUALITIES: DownloadQuality[] = ['2160p', '1080p', '720p', '480p']

export function PlaybackSettings() {
  const watch = useWatchSettings()
  const downloads = useDownloadSettings()
  const seekOff = !watch.gestureSeekEnabled
  return (
    <Screen title="Playback & progress" largeTitle={false}>
      <View layout={{ height: 12 }} />
      <Section header="Episodes">
        <ToggleRow title="Skip openings and endings" subtitle="When skip times are known" value={watch.autoSkipOpEd}
          onValueChange={autoSkipOpEd => setWatchSettings({ autoSkipOpEd })} />
        <ToggleRow title="Autoplay next episode" subtitle="Starts after 5 seconds" value={watch.autoplayNext}
          onValueChange={autoplayNext => setWatchSettings({ autoplayNext })} />
      </Section>
      <Section header="Seeking" footer={seekOff ? 'Turn on tap to seek to change these.' : 'Tap either side of the video to jump back or forward.'}>
        <ToggleRow title="Tap to seek" value={watch.gestureSeekEnabled}
          onValueChange={gestureSeekEnabled => setWatchSettings({ gestureSeekEnabled })} />
        <SliderRow title="Double tap" value={watch.doubleTapSeekSec} min={5} max={30} step={1} disabled={seekOff}
          format={value => `${value}s`} onValueChange={doubleTapSeekSec => setWatchSettings({ doubleTapSeekSec })} />
        <SliderRow title="Triple tap" value={watch.tripleTapSeekSec} min={0} max={90} step={10} disabled={seekOff}
          format={value => value === 0 ? 'Off' : `${value}s`} onValueChange={tripleTapSeekSec => setWatchSettings({ tripleTapSeekSec })} />
      </Section>
      <Section header="Streaming" footer="Default quality applies to streaming and downloads.">
        <PickerRow title="Default quality" value={downloads.preferredQuality} options={QUALITIES.map(value => ({ value, label: value }))}
          onChange={value => setDownloadSettings({ preferredQuality: value as DownloadQuality })} />
        <ToggleRow title="Low data" subtitle="Prefer smaller streams on slow connections" value={watch.lowData}
          onValueChange={lowData => setWatchSettings({ lowData })} />
        <ToggleRow title="Buffer ahead" subtitle="Load more video to ride out weak signal" value={watch.bufferAhead}
          onValueChange={bufferAhead => setWatchSettings({ bufferAhead })} />
      </Section>
      <Section header="Progress" footer="Your connected lists update when you reach this point in an episode.">
        <SliderRow title="Mark as watched at" value={watch.markWatchedAtPercent} min={70} max={100} step={5}
          format={value => `${value}%`} onValueChange={markWatchedAtPercent => setWatchSettings({ markWatchedAtPercent })} />
      </Section>
    </Screen>
  )
}
