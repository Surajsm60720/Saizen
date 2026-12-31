import { useRef, useState } from 'react'
import { displayTitle, formatSource, type AnimeRelationNode } from '@/lib/anilist'
import { mergeFacts, parseBiography, portrait, type Credit, type Fact, type PersonLink } from '@/lib/app/people'
import { profileFailureMessage } from '@/lib/app/useProfile'
import { malToAnilistId } from '@/lib/catalog/idMap'
import { openMedia, useNav } from '@/nav/routes'
import {
  BlurredImage, Button, EmptyState, Facts, Icon, PersonCard, PosterCard, Pressable, Prose, Rail, RemoteImage, Screen,
  SectionHeader, Spinner, Text, View, palette, toast, useTheme,
} from '@/ui'

/** Opens credits. MAL fallback credits have negative ids that need an AniList match first. */
export function useOpenCredit(from?: number) {
  const nav = useNav()
  const matching = useRef(false)
  return async (media: AnimeRelationNode) => {
    if (media.id > 0) return openMedia(nav, media.id, media.type, from)
    if (matching.current) return
    matching.current = true
    toast('Finding this title…')
    const id = media.type === 'ANIME' ? await malToAnilistId(-media.id) : null
    matching.current = false
    if (!nav.isFocused()) return
    if (id) openMedia(nav, id, 'ANIME')
    else toast('This title isn’t available right now')
  }
}

export function ProfileStatus({
  title,
  id = 0,
  failed,
  outage = false,
  retry
}: {
  title: string
  id?: number
  failed: boolean
  outage?: boolean
  retry: () => void
}) {
  const copy = profileFailureMessage(id, outage)
  return (
    <Screen title={title} largeTitle={false}>
      {failed ? (
        <EmptyState symbol="exclamationmark.triangle" title={copy.title} message={copy.message}
          action={<Button title="Retry" fill={false} onPress={retry} />} />
      ) : (
        <View layout={{ paddingTop: 120, alignItems: 'center' }}><Spinner /></View>
      )}
    </Screen>
  )
}

export function ProfileHeader({ name, native, detail, image, symbol = 'person.fill' }: {
  name: string
  native?: string | null
  detail?: string
  image?: string | null
  symbol?: string
}) {
  const theme = useTheme()
  const uri = portrait(image)
  return (
    <View layout={{ paddingTop: 112, paddingHorizontal: 24, paddingBottom: 4, alignItems: 'center' }}>
      {uri !== null && (
        <View layout={{ position: 'absolute', left: 0, right: 0, top: 0, height: 330 }} style={{ opacity: 0.5 }}>
          <BlurredImage uri={uri} layout={{ width: '100%', height: '100%' }} />
          <View
            layout={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0 }}
            style={{
              background: {
                type: 'linear-gradient', colors: [palette.bg + '33', palette.bg + '66', palette.bg],
                locations: [0, 0.5, 1], start: { x: 0.5, y: 0 }, end: { x: 0.5, y: 1 },
              },
            }}
          />
        </View>
      )}
      {uri !== null ? (
        <RemoteImage uri={uri} layout={{ width: 140, height: 200 }} radius={16} />
      ) : (
        <View layout={{ width: 140, height: 200, alignItems: 'center', justifyContent: 'center' }}
          style={{ background: theme.cell, cornerRadius: 16, cornerCurve: 'continuous' }}>
          <Icon symbol={symbol} size={48} color={theme.text3} />
        </View>
      )}
      <Text variant="display" align="center" layout={{ marginTop: 18 }}>{name}</Text>
      {Boolean(native) && <Text variant="subhead" align="center" layout={{ marginTop: 6 }}>{native!}</Text>}
      {Boolean(detail) && <Text variant="subhead" align="center" layout={{ marginTop: 6 }}>{detail!}</Text>}
    </View>
  )
}

export function About({ heading = 'About', description, facts = [] }: {
  heading?: string
  description?: string | null
  facts?: Array<{ label: string; value?: string | null }>
}) {
  const theme = useTheme()
  const [expanded, setExpanded] = useState(false)
  const [reveal, setReveal] = useState(false)
  const bio = parseBiography(description, reveal)
  const rows: Fact[] = mergeFacts(facts, bio.facts)
  const toggle = () => {
    setReveal(!reveal)
    if (!reveal) setExpanded(true)
  }
  const label = reveal ? 'Hide spoilers' : 'Show spoilers'
  return (
    <>
      {rows.length > 0 && <View layout={{ paddingTop: 20 }}><Facts items={rows} /></View>}
      {(Boolean(bio.text) || bio.hasSpoilers) && <SectionHeader title={heading} />}
      {Boolean(bio.text) && <Prose text={bio.text} expanded={expanded} onToggle={() => setExpanded(!expanded)} />}
      {bio.hasSpoilers && (
        <Pressable onPress={toggle} accessibilityLabel={label} layout={{ marginHorizontal: 16, minHeight: 44, justifyContent: 'center' }}>
          <Text variant="body" color={theme.accent}>{label}</Text>
        </Pressable>
      )}
    </>
  )
}

export function PeopleRail({ title, people, kind, from }: {
  title: string
  people: PersonLink[]
  kind: 'Character' | 'Staff'
  from?: number
}) {
  const nav = useNav()
  if (people.length === 0) return null
  return (
    <>
      <SectionHeader title={title} />
      <Rail height={176}>{people.map(person => (
        <PersonCard key={person.id} name={person.name} uri={person.image} subtitle={person.role}
          onPress={() => nav.push(kind, { id: person.id, from })} />
      ))}</Rail>
    </>
  )
}

export function CreditRail({ title, credits, from }: { title: string; credits: Credit[]; from?: number }) {
  const openCredit = useOpenCredit(from)
  if (credits.length === 0) return null
  return (
    <>
      <SectionHeader title={title} />
      <Rail>{credits.map(({ media, roles }) => (
        <PosterCard key={media.id} title={displayTitle(media)} uri={media.coverImage?.large}
          subtitle={[formatSource(media.type), roles.join(', ') || media.seasonYear].filter(Boolean).join(' · ')}
          onPress={() => void openCredit(media)} />
      ))}</Rail>
    </>
  )
}
