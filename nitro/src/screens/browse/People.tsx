import { useEffect, useState } from 'react'
import {
  displayTitle,
  fetchCharacter,
  fetchCharacterMediaPage,
  fetchStaff,
  fetchStaffCharactersPage,
  fetchStaffMediaPage,
  formatSource,
  type CharacterMediaEdge,
  type StaffCharacterEdge,
  type StaffMediaEdge
} from '@/lib/anilist'
import {
  characterCredits, characterFacts, characterVoices, nativeName, personName, staffCredits, staffFacts, voiceRoles,
} from '@/lib/app/people'
import { useProfile } from '@/lib/app/useProfile'
import { useNav, useParams } from '@/nav/routes'
import { Button, EmptyState, Row, Screen, SectionHeader, Thumbnail, View, toast } from '@/ui'
import { About, CreditRail, PeopleRail, ProfileHeader, ProfileStatus, useOpenCredit } from './profile'

const CREDITS_SHOWN = 8

export function Character() {
  const { id, from } = useParams<'Character'>()
  const nav = useNav()
  const { data, failed, outage, retry } = useProfile(id, fetchCharacter)
  const [extraEdges, setExtraEdges] = useState<CharacterMediaEdge[]>([])
  const [mediaPage, setMediaPage] = useState(1)
  const [hasMoreMedia, setHasMoreMedia] = useState(false)
  const [loadingMore, setLoadingMore] = useState(false)

  useEffect(() => {
    setExtraEdges([])
    setMediaPage(1)
    setHasMoreMedia(Boolean(data?.media?.pageInfo?.hasNextPage))
    setLoadingMore(false)
  }, [id, data])

  if (!data) return <ProfileStatus title="Character" id={id} failed={failed} outage={outage} retry={retry} />

  const merged = {
    ...data,
    media: {
      ...data.media,
      edges: [...(data.media?.edges ?? []), ...extraEdges]
    }
  }
  const name = personName(merged)
  const voices = characterVoices(merged, from)

  const loadMore = async () => {
    if (loadingMore || !hasMoreMedia) return
    setLoadingMore(true)
    try {
      const next = await fetchCharacterMediaPage(id, mediaPage + 1)
      setExtraEdges((prev) => [...prev, ...next.edges])
      setMediaPage((p) => p + 1)
      setHasMoreMedia(next.hasNextPage)
    } catch {
      toast('Couldn’t load more appearances')
    } finally {
      setLoadingMore(false)
    }
  }

  return (
    <Screen title={name} transparent bleed>
      <ProfileHeader name={name} native={nativeName(merged)} image={merged.image?.large} />
      {voices.length > 0 && <>
        <SectionHeader title={voices.length > 1 ? 'Voice actors' : 'Voice actor'} />
        {voices.map((actor, index) => (
          <Row key={actor.id} title={actor.name} subtitle="Japanese" leading={<Thumbnail uri={actor.image} />}
            first={index === 0} separatorInset={76} chevron onPress={() => nav.push('Staff', { id: actor.id, from })} />
        ))}
      </>}
      <About key={id} description={merged.description} facts={characterFacts(merged)} />
      <CreditRail title="Appears in" credits={characterCredits(merged, from)} from={from} />
      {hasMoreMedia && (
        <View layout={{ marginHorizontal: 16, marginTop: 12 }}>
          <Button title={loadingMore ? 'Loading…' : 'Load more'} variant="secondary" loading={loadingMore} onPress={() => void loadMore()} />
        </View>
      )}
    </Screen>
  )
}

export function Staff() {
  const { id, from } = useParams<'Staff'>()
  const openCredit = useOpenCredit(from)
  const [all, setAll] = useState(false)
  const { data, failed, outage, retry } = useProfile(id, fetchStaff)
  const [extraChars, setExtraChars] = useState<StaffCharacterEdge[]>([])
  const [charPage, setCharPage] = useState(1)
  const [hasMoreChars, setHasMoreChars] = useState(false)
  const [loadingChars, setLoadingChars] = useState(false)
  const [extraMedia, setExtraMedia] = useState<StaffMediaEdge[]>([])
  const [mediaPage, setMediaPage] = useState(1)
  const [hasMoreMedia, setHasMoreMedia] = useState(false)
  const [loadingMedia, setLoadingMedia] = useState(false)

  useEffect(() => {
    setAll(false)
    setExtraChars([])
    setCharPage(1)
    setHasMoreChars(Boolean(data?.characters?.pageInfo?.hasNextPage))
    setLoadingChars(false)
    setExtraMedia([])
    setMediaPage(1)
    setHasMoreMedia(Boolean(data?.staffMedia?.pageInfo?.hasNextPage))
    setLoadingMedia(false)
  }, [id, data])

  if (!data) return <ProfileStatus title="Staff" id={id} failed={failed} outage={outage} retry={retry} />

  const merged = {
    ...data,
    characters: {
      ...data.characters,
      edges: [...(data.characters?.edges ?? []), ...extraChars]
    },
    staffMedia: {
      ...data.staffMedia,
      edges: [...(data.staffMedia?.edges ?? []), ...extraMedia]
    }
  }
  const name = personName(merged)
  const voiced = voiceRoles(merged, displayTitle, from)
  const credits = staffCredits(merged, from)

  const loadMoreChars = async () => {
    if (loadingChars || !hasMoreChars) return
    setLoadingChars(true)
    try {
      const next = await fetchStaffCharactersPage(id, charPage + 1)
      setExtraChars((prev) => [...prev, ...next.edges])
      setCharPage((p) => p + 1)
      setHasMoreChars(next.hasNextPage)
    } catch {
      toast('Couldn’t load more voice roles')
    } finally {
      setLoadingChars(false)
    }
  }

  const loadMoreMedia = async () => {
    if (loadingMedia || !hasMoreMedia) return
    setLoadingMedia(true)
    try {
      const next = await fetchStaffMediaPage(id, mediaPage + 1)
      setExtraMedia((prev) => [...prev, ...next.edges])
      setMediaPage((p) => p + 1)
      setHasMoreMedia(next.hasNextPage)
      setAll(true)
    } catch {
      toast('Couldn’t load more credits')
    } finally {
      setLoadingMedia(false)
    }
  }

  return (
    <Screen title={name} transparent bleed>
      <ProfileHeader name={name} native={nativeName(merged)} image={merged.image?.large} />
      <About key={id} description={merged.description} facts={staffFacts(merged)} />
      <PeopleRail title="Voice roles" people={voiced} kind="Character" from={from} />
      {hasMoreChars && (
        <View layout={{ marginHorizontal: 16, marginTop: 12 }}>
          <Button title={loadingChars ? 'Loading…' : 'Load more voice roles'} variant="secondary" loading={loadingChars} onPress={() => void loadMoreChars()} />
        </View>
      )}
      {credits.length > 0 && <SectionHeader title={hasMoreMedia ? `Credits (${credits.length}+)` : `Credits (${credits.length})`} />}
      {credits.slice(0, all ? undefined : CREDITS_SHOWN).map(({ media, roles }, index) => (
        <Row key={media.id} title={displayTitle(media)}
          subtitle={[[formatSource(media.type), media.seasonYear].filter(Boolean).join(' · '), roles.join(', ')].filter(Boolean).join('\n')}
          subtitleLines={3} leading={<Thumbnail uri={media.coverImage?.large} />} first={index === 0} separatorInset={76}
          chevron onPress={() => void openCredit(media)} />
      ))}
      {credits.length > CREDITS_SHOWN && !all && (
        <View layout={{ marginHorizontal: 16, marginTop: 12 }}>
          <Button title={`Show all ${credits.length}${hasMoreMedia ? '+' : ''}`} variant="secondary" onPress={() => setAll(true)} />
        </View>
      )}
      {hasMoreMedia && (all || credits.length <= CREDITS_SHOWN) && (
        <View layout={{ marginHorizontal: 16, marginTop: 12 }}>
          <Button title={loadingMedia ? 'Loading…' : 'Load more credits'} variant="secondary" loading={loadingMedia} onPress={() => void loadMoreMedia()} />
        </View>
      )}
      {credits.length > CREDITS_SHOWN && all && !hasMoreMedia && (
        <View layout={{ marginHorizontal: 16, marginTop: 12 }}>
          <Button title="Show fewer" variant="secondary" onPress={() => setAll(false)} />
        </View>
      )}
      {voiced.length === 0 && credits.length === 0 && (
        <EmptyState symbol="film" title="No credits yet" message="AniList has no titles listed for this person." />
      )}
    </Screen>
  )
}
