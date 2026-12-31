import { useState } from 'react'
import type { ListEditPayload } from './sheets'
import { displayTitle, formatSource, mainStudioName, stripHtml } from '@/lib/anilist'
import { useTitle } from '@/lib/app/useTitle'
import { getPlaybackController } from '@/lib/app/playbackController'
import { groupCredits } from '@/lib/app/people'
import { openMedia, useNav, useParams } from '@/nav/routes'
import { CreditRail, PeopleRail } from '../browse/profile'
import {
  Button, DetailHeader, EmptyState, Facts, IconButton, Prose, Row,
  Screen, SectionHeader, SegmentedControl, Spinner, Thumbnail, ToggleRow, View,
  clipboardSet, menu, toast,
} from '@/ui'

const tabs = { overview: 'Episodes', about: 'About', franchise: 'Relations' } as const

const THEMES_SHOWN = 4

export function Anime() {
  const { id } = useParams<'Anime'>()
  const nav = useNav()
  const title = useTitle(id)
  const { media, episodes, continueEpisode, downloadedEps, queuedEps } = title
  const [expanded, setExpanded] = useState(false)
  const [page, setPage] = useState(0)
  const [allThemes, setAllThemes] = useState(false)
  const controller = getPlaybackController()
  if (!media) {
    return (
      <Screen title="Anime" largeTitle={false}>
        {title.loading ? <Spinner /> :
          <EmptyState symbol="exclamationmark.triangle" title="Couldn’t load this title" message="Try again when you’re online."
            action={<Button title="Retry" onPress={title.reload} />} />}
      </Screen>
    )
  }
  const context = { media, episodes, downloadedByEp: title.downloadedByEp, autoSave: title.autoSave, unavailableEps: title.unavailableEps }
  const next = continueEpisode ?? episodes.find(ep => !ep.unreleased)
  const play = (episode: typeof episodes[number], auto: boolean) => void controller.searchSources(context, episode, auto)
  const name = displayTitle(media)
  const facts = [
    { label: 'Status', value: media.status?.replaceAll('_', ' ').toLowerCase() ?? '' },
    { label: 'Studio', value: mainStudioName(media) ?? '' },
    { label: 'Source', value: formatSource(media.source) ?? '' },
    { label: 'Genres', value: media.genres?.join(', ') ?? '' },
  ].filter(row => row.value)
  const listLabel = title.listEntry ? 'Edit list entry' : 'Add to list'
  const openList = () => nav.push('ListEdit', {
    payload: { media, hint: title.listEntry, connected: title.listConnected, onSaved: title.setListEntry } satisfies ListEditPayload,
  })
  const openCollections = () => nav.push('Collections', {
    payload: { item: { id: media.id, title: name, cover: media.coverImage?.large ?? null } },
  })
  const openDownloads = () => nav.push('DownloadPicker', { payload: { context } })
  const more = async () => {
    const choice = await menu(name, [
      { id: 'list', title: listLabel, symbol: title.listEntry ? 'checkmark.circle' : 'plus.circle' },
      { id: 'collections', title: 'Add to a collection', symbol: 'rectangle.stack.badge.plus' },
      { id: 'downloads', title: 'Open Downloads', symbol: 'arrow.down.circle' },
    ])
    if (choice === 'list') openList()
    if (choice === 'collections') openCollections()
    if (choice === 'downloads') nav.push('Downloads')
  }
  const start = page * 12
  const description = stripHtml(media.description)
  return (
    <Screen title={name} transparent bleed>
      <DetailHeader title={name} uri={media.bannerImage ?? media.coverImage?.extraLarge ?? media.coverImage?.large}
        subtitle={[media.format, media.seasonYear, media.episodes ? media.episodes + ' episodes' : null,
          media.averageScore ? media.averageScore + '%' : null].filter(Boolean).join(' · ')}
        actions={next ? <>
          <Button variant="primary" symbol="play.fill" title={continueEpisode ? 'Continue EP ' + next.number : 'Watch'}
            layout={{ flex: 1 }} onPress={() => play(next, true)} />
          <IconButton variant="glass" accessibilityLabel="Choose source" symbol="list.bullet" onPress={() => play(next, false)} />
          {!title.adult && <IconButton variant="glass" accessibilityLabel="Download episodes" symbol="arrow.down.circle"
            onPress={openDownloads} />}
          <IconButton variant="glass" accessibilityLabel="More actions" symbol="ellipsis" onPress={() => void more()} />
        </> : <>
          <IconButton variant="glass" accessibilityLabel={listLabel} symbol={title.listEntry ? 'checkmark.circle' : 'plus.circle'} onPress={openList} />
          <IconButton variant="glass" accessibilityLabel="Add to a collection" symbol="rectangle.stack.badge.plus" onPress={openCollections} />
        </>} />
      <SegmentedControl options={Object.values(tabs)} value={tabs[title.detailTab]}
        onChange={value => title.setDetailTab(value === 'Episodes' ? 'overview' : value === 'About' ? 'about' : 'franchise')} />
      {title.detailTab === 'overview' && <>
        {!title.incognito && <ToggleRow title="Save next episode" value={title.autoSave} onValueChange={title.setAutoSave} />}
        {episodes.length === 0 ? <EmptyState symbol="clock" title="No episodes yet" message="Check back when this title airs." /> :
          <>
            <SectionHeader title="Episodes" accessory={String(episodes.length)} />
            {page > 0 && <Button title="Previous episodes" variant="tinted" onPress={() => setPage(page - 1)} />}
            {episodes.slice(start, start + 12).map(ep => (
              <Row key={ep.number} disabled={ep.unreleased} title={ep.title}
                subtitle={['Episode ' + ep.number, ep.meta, ep.unreleased ? 'Upcoming' : downloadedEps.has(ep.number) ? 'Saved' :
                  queuedEps.has(ep.number) ? 'In queue' : ep.watched ? 'Watched' : ep.number === continueEpisode?.number ? 'Continue' : null]
                  .filter(Boolean).join(' · ')}
                leading={<Thumbnail wide uri={ep.thumbnail ?? media.bannerImage ?? media.coverImage?.large} />}
                separatorInset={140} chevron onPress={() => play(ep, downloadedEps.has(ep.number))} />
            ))}
            {start + 12 < episodes.length && <Button title="Next episodes" variant="tinted" onPress={() => setPage(page + 1)} />}
          </>}
      </>}
      {title.detailTab === 'about' && <>
        {Boolean(description) && <>
          <SectionHeader title="Story" />
          <Prose text={description} expanded={expanded} onToggle={() => setExpanded(!expanded)} />
        </>}
        <SectionHeader title="Information" />
        <Facts items={facts} />
        {title.themes.length > 0 && <SectionHeader title="Opening & Ending" />}
        {title.themes.slice(0, allThemes ? undefined : THEMES_SHOWN).map(track => <Row key={track.id} title={track.title} subtitle={[track.kind, ...track.artists].join(' · ')}
          symbol="music.note" onPress={() => { clipboardSet(track.title); toast('Copied song title') }} />)}
        {title.themes.length > THEMES_SHOWN && (
          <View layout={{ marginHorizontal: 16, marginTop: 12 }}>
            <Button title={allThemes ? 'Show fewer songs' : `Show all ${title.themes.length} songs`} variant="secondary"
              onPress={() => setAllThemes(!allThemes)} />
          </View>
        )}
        <CreditRail title="Source material" from={id}
          credits={groupCredits(title.sourceMaterials.map(item => ({ media: item.media })))} />
        <PeopleRail title="Characters" people={title.characters} kind="Character" from={id} />
        <PeopleRail title="Voice actors" people={title.voiceActors} kind="Staff" from={id} />
        <PeopleRail title="Staff" people={title.staff} kind="Staff" from={id} />
        <CreditRail title="More like this" from={id}
          credits={groupCredits((media.recommendations?.nodes ?? []).map(item => ({ media: item.mediaRecommendation })))} />
      </>}
      {title.detailTab === 'franchise' && <>
        <SectionHeader title="Watch order" />
        {title.franchiseLoading && <Spinner />}
        {!title.franchiseLoading && title.related.length === 0 && <EmptyState symbol="rectangle.stack" title="No related titles" message="" />}
        {title.related.map(item => <Row key={item.id} title={displayTitle(item.media)}
          subtitle={item.isCurrent ? 'This title' : item.relationType?.replaceAll('_', ' ').toLowerCase()}
          leading={<Thumbnail uri={item.media.coverImage?.large} />} chevron={!item.isCurrent}
          onPress={item.isCurrent ? undefined : () => openMedia(nav, item.id, item.media.type, id)} />)}
      </>}
    </Screen>
  )
}
