import { displayTitle, fetchMedia, formatSource } from '@/lib/anilist'
import { crewOf, formatPartialDate, groupCredits } from '@/lib/app/people'
import { useProfile } from '@/lib/app/useProfile'
import { useParams } from '@/nav/routes'
import { EmptyState, Row, Screen, SectionHeader, Thumbnail, View } from '@/ui'
import { About, CreditRail, PeopleRail, ProfileHeader, ProfileStatus, useOpenCredit } from './profile'

export function Manga() {
  const { id, from } = useParams<'Manga'>()
  const openCredit = useOpenCredit(from)
  const { data: media, failed, retry } = useProfile(id, fetchMedia)
  if (!media) return <ProfileStatus title="Manga" failed={failed} retry={retry} />
  if (media.isAdult) {
    return (
      <Screen title="Manga" largeTitle={false}>
        <EmptyState symbol="eye.slash" title="Not available here" message="This title is marked as adult content." />
      </Screen>
    )
  }
  const name = displayTitle(media)
  const original = media.title?.native || media.title?.romaji
  const relations = media.relations?.edges ?? []
  const adapted = (edge: typeof relations[number]) => edge.relationType === 'ADAPTATION' && edge.node?.type === 'ANIME'
  const adaptations = groupCredits(relations.filter(adapted).map(edge => ({ media: edge.node })), from)
  const related = groupCredits(relations.filter(edge => !adapted(edge)).map(edge => ({ media: edge.node, role: edge.relationType })))
  return (
    <Screen title={name} transparent bleed>
      <ProfileHeader name={name} native={original === name ? null : original} image={media.coverImage?.extraLarge ?? media.coverImage?.large}
        symbol="book.closed.fill" detail={[formatSource(media.format) ?? 'Manga', media.seasonYear ?? media.startDate?.year].filter(Boolean).join(' · ')} />
      <About key={id} heading="Synopsis" description={media.description} facts={[
        { label: 'Status', value: formatSource(media.status) },
        { label: 'Started', value: formatPartialDate(media.startDate) },
        { label: 'Volumes', value: media.volumes ? String(media.volumes) : null },
        { label: 'Chapters', value: media.chapters ? String(media.chapters) : null },
        { label: 'Genres', value: media.genres?.join(', ') },
        { label: 'Score', value: media.averageScore ? media.averageScore + '%' : null },
      ]} />
      {adaptations.length > 0 && <SectionHeader title="Anime adaptations" />}
      {adaptations.map(({ media: anime }, index) => (
        <Row key={anime.id} title={displayTitle(anime)} subtitle={[anime.format, anime.seasonYear].filter(Boolean).join(' · ')}
          leading={<Thumbnail uri={anime.coverImage?.large} />} first={index === 0} separatorInset={76} chevron
          onPress={() => void openCredit(anime)} />
      ))}
      <PeopleRail title="Creators" people={crewOf(media.staff?.edges)} kind="Staff" from={from} />
      <CreditRail title="Related titles" credits={related} from={from ?? id} />
      <View layout={{ height: 8 }} />
    </Screen>
  )
}
