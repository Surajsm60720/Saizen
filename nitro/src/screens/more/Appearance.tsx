import { useMemo } from 'react'
import { displayTitle, peekHomeRails } from '@/lib/anilist'
import { useAppearance } from '@/lib/app/hooks'
import {
  ACCENT_SWATCHES, appearanceFromHex, appearanceTokens, resetAppearance, setAppearance,
} from '@/lib/theme/appearance'
import {
  Icon, Pressable, RemoteImage, Row, Screen, Section, SliderRow, Text, ToggleRow, View, confirm, pickColor, toast, useTheme,
} from '@/ui'

/** Accent math rounds, so a chosen swatch can come back a step off. */
function sameColor(a: string, b: string): boolean {
  const parse = (hex: string) => [1, 3, 5].map(i => Number.parseInt(hex.slice(i, i + 2), 16))
  const x = parse(a.toLowerCase())
  const y = parse(b.toLowerCase())
  return x.every((v, i) => Math.abs(v - y[i]!) <= 3)
}

function Preview({ glass, frosted }: { glass: number; frosted: boolean }) {
  const theme = useTheme()
  const sample = useMemo(() => {
    const rails = peekHomeRails()
    return rails?.trending[0] ?? rails?.seasonal[0] ?? null
  }, [])
  const uri = sample?.bannerImage || sample?.coverImage?.extraLarge || sample?.coverImage?.large
  // Mirrors the old app: more transparency, less fill. Frosted adds a lighter, milkier fill.
  const alpha = Math.max(0.12, 0.94 - (glass / 100) * 0.82)
  const fill = frosted ? `rgba(58, 58, 62, ${Math.min(0.96, alpha + 0.08).toFixed(2)})` : `rgba(18, 18, 22, ${alpha.toFixed(2)})`
  return (
    <View layout={{ marginHorizontal: 16, marginTop: 12, marginBottom: 26, height: 190 }}>
      <RemoteImage uri={uri} layout={{ width: '100%', height: '100%' }} radius={24} />
      <View layout={{ position: 'absolute', left: 12, right: 12, bottom: 12, flexDirection: 'row', alignItems: 'center',
        gap: 12, paddingLeft: 16, paddingRight: 8, paddingVertical: 8 }}
        style={{ background: fill, cornerRadius: 30, cornerCurve: 'continuous' }}>
        <View layout={{ flex: 1 }}>
          <Text variant="headline" color="#ffffff" numberOfLines={1}>{sample ? displayTitle(sample) : 'Saizen'}</Text>
          <Text variant="caption" color="#ffffffcc">Episode 1</Text>
        </View>
        <View layout={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}
          style={{ background: theme.accent, cornerRadius: 22 }}>
          <Icon symbol="play.fill" size={18} color={theme.onAccent} />
        </View>
      </View>
    </View>
  )
}

export function Appearance() {
  const theme = useTheme()
  const appearance = useAppearance()
  const accent = appearanceTokens(appearance).accentHex.toLowerCase()
  const swatch = ACCENT_SWATCHES.find(item => sameColor(item.hex, accent))

  const choose = (hex: string) => {
    const next = appearanceFromHex(hex, appearance.contrast, appearance.glass, appearance.frosted)
    if (next) setAppearance(next)
  }

  const custom = async () => {
    const hex = await pickColor(accent)
    if (hex) choose(hex)
  }

  const reset = async () => {
    if (!await confirm('Reset appearance?', 'The accent, transparency and frosted setting go back to how they started.', { confirmTitle: 'Reset' })) return
    resetAppearance()
    toast('Appearance reset')
  }

  return (
    <Screen title="Appearance" largeTitle={false}>
      <Preview glass={appearance.glass} frosted={appearance.frosted} />
      <Section header="Accent">
        <View layout={{ flexDirection: 'row', flexWrap: 'wrap', paddingHorizontal: 8, paddingVertical: 8 }}>
          {ACCENT_SWATCHES.map(item => {
            const selected = swatch?.id === item.id
            return (
              <View key={item.id} layout={{ width: '25%', alignItems: 'center', paddingVertical: 8 }}>
              <Pressable accessibilityLabel={item.label} accessibilityTraits={selected ? ['button', 'selected'] : ['button']}
                onPress={() => choose(item.hex)}>
                <View layout={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}
                  style={{ background: item.hex, cornerRadius: 22 }}>
                  {selected && <Icon symbol="checkmark" size={18} color="#141416" weight="bold" />}
                </View>
              </Pressable>
              </View>
            )
          })}
        </View>
        <Row title="Custom color" value={swatch ? undefined : accent.toUpperCase()} onPress={() => void custom()}
          trailing={<View layout={{ width: 22, height: 22 }} style={{ background: theme.accent, cornerRadius: 11 }} />} />
      </Section>
      <Section header="Floating controls" footer="The tab bar and navigation buttons follow iOS. These settings change Saizen’s own floating controls, like the bar over the player artwork.">
        <SliderRow title="Transparency" value={appearance.glass} min={0} max={100} step={1} format={value => `${value}%`}
          onValueChange={glass => setAppearance({ glass })} />
        <ToggleRow title="Frosted" subtitle="Blur the artwork behind controls" value={appearance.frosted}
          onValueChange={frosted => setAppearance({ frosted })} />
      </Section>
      <Section>
        <Row title="Reset appearance" tone="destructive" onPress={() => void reset()} />
      </Section>
    </Screen>
  )
}
