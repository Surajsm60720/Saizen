import { useState } from 'react'
import { CHANGELOG, type ChangelogEntry } from '@/lib/version'
import { Icon, Row, Screen, Section, Text, View, useTheme } from '@/ui'

function formatDate(date: string): string {
  const parsed = new Date(`${date}T12:00:00`)
  if (Number.isNaN(parsed.getTime())) return date
  return parsed.toLocaleDateString('en', { month: 'short', day: 'numeric', year: 'numeric' })
}

function Highlights({ entry }: { entry: ChangelogEntry }) {
  const theme = useTheme()
  return (
    <View layout={{ paddingHorizontal: 16, paddingBottom: 14, gap: 8 }}>
      {entry.highlights.map(line => (
        <View key={line} layout={{ flexDirection: 'row', gap: 8 }}>
          <Text variant="subhead" color={theme.text2}>•</Text>
          <Text variant="subhead" color={theme.text} layout={{ flex: 1 }}>{line}</Text>
        </View>
      ))}
    </View>
  )
}

export function Changelog() {
  const theme = useTheme()
  const [latest, ...earlier] = CHANGELOG
  const [open, setOpen] = useState<string[]>([])
  return (
    <Screen title="Changelog" largeTitle={false}>
      <View layout={{ height: 12 }} />
      {latest !== undefined && (
        <Section header="Latest">
          <Row title={latest.title} subtitle={`Saizen ${latest.version} · ${formatDate(latest.date)}`} />
          <Highlights entry={latest} />
        </Section>
      )}
      {earlier.length > 0 && (
        <Section header="Earlier versions">
          {earlier.map(entry => {
            const expanded = open.includes(entry.version)
            return (
              <View key={entry.version}>
                <Row title={entry.title} subtitle={`${entry.version} · ${formatDate(entry.date)}`}
                  trailing={<Icon symbol={expanded ? 'chevron.up' : 'chevron.down'} size={14} color={theme.text3} weight="semibold" />}
                  accessibilityLabel={`${entry.title}, ${entry.version}, ${expanded ? 'expanded' : 'collapsed'}`}
                  onPress={() => setOpen(expanded ? open.filter(v => v !== entry.version) : [...open, entry.version])} />
                {expanded && <Highlights entry={entry} />}
              </View>
            )
          })}
        </Section>
      )}
    </Screen>
  )
}
