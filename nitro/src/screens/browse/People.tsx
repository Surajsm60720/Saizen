import { useState } from 'react'
import { displayTitle, fetchCharacter, fetchStaff, formatSource } from '@/lib/anilist'
import {
  characterCredits, characterFacts, characterVoices, nativeName, personName, staffCredits, staffFacts, voiceRoles,
} from '@/lib/app/people'
import { useProfile } from '@/lib/app/useProfile'
import { useNav, useParams } from '@/nav/routes'
import { Button, EmptyState, Row, Screen, SectionHeader, Thumbnail, View } from '@/ui'
import { About, CreditRail, PeopleRail, ProfileHeader, ProfileStatus, useOpenCredit } from './profile'

const CREDITS_SHOWN = 8

export function Character() {
  const { id, from } = useParams<'Character'>()
  const nav = useNav()
  const { data, failed, retry } = useProfile(id, fetchCharacter)
  if (!data) return <ProfileStatus title="Character" failed={failed} retry={retry} />
  const name = personName(data)
  const voices = characterVoices(data, from)
  return (
    <Screen title={name} transparent bleed>
      <ProfileHeader name={name} native={nativeName(data)} image={data.image?.large} />
      {voices.length > 0 && <>
        <SectionHeader title={voices.length > 1 ? 'Voice actors' : 'Voice actor'} />
        {voices.map((actor, index) => (
          <Row key={actor.id} title={actor.name} subtitle="Japanese" leading={<Thumbnail uri={actor.image} />}
            first={index === 0} separatorInset={76} chevron onPress={() => nav.push('Staff', { id: actor.id, from })} />
        ))}
      </>}
      <About key={id} description={data.description} facts={characterFacts(data)} />
      <CreditRail title="Appears in" credits={characterCredits(data, from)} from={from} />
    </Screen>
  )
}

export function Staff() {
  const { id, from } = useParams<'Staff'>()
  const openCredit = useOpenCredit(from)
  const [all, setAll] = useState(false)
  const { data, failed, retry } = useProfile(id, fetchStaff)
  if (!data) return <ProfileStatus title="Staff" failed={failed} retry={retry} />
  const name = personName(data)
  const voiced = voiceRoles(data, displayTitle, from)
  const credits = staffCredits(data, from)
  return (
    <Screen title={name} transparent bleed>
      <ProfileHeader name={name} native={nativeName(data)} image={data.image?.large} />
      <About key={id} description={data.description} facts={staffFacts(data)} />
      <PeopleRail title="Voice roles" people={voiced} kind="Character" from={from} />
      {credits.length > 0 && <SectionHeader title="Credits" />}
      {credits.slice(0, all ? undefined : CREDITS_SHOWN).map(({ media, roles }, index) => (
        <Row key={media.id} title={displayTitle(media)}
          subtitle={[[formatSource(media.type), media.seasonYear].filter(Boolean).join(' · '), roles.join(', ')].filter(Boolean).join('\n')}
          subtitleLines={3} leading={<Thumbnail uri={media.coverImage?.large} />} first={index === 0} separatorInset={76}
          chevron onPress={() => void openCredit(media)} />
      ))}
      {credits.length > CREDITS_SHOWN && (
        <View layout={{ marginHorizontal: 16, marginTop: 12 }}>
          <Button title={all ? 'Show fewer' : `Show all ${credits.length}`} variant="secondary" onPress={() => setAll(!all)} />
        </View>
      )}
      {voiced.length === 0 && credits.length === 0 && (
        <EmptyState symbol="film" title="No credits yet" message="AniList has no titles listed for this person." />
      )}
    </Screen>
  )
}
