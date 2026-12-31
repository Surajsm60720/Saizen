import { displayTitle, type AnimeMedia } from '@/lib/anilist'
import { useHome } from '@/lib/app/useHome'
import { getPlaybackController } from '@/lib/app/playbackController'
import { getWatchProgress } from '@/lib/watch/progress'
import { openMedia, openSearch, useNav } from '@/nav/routes'
import { Button, EmptyState, Hero, PosterCard, Rail, Screen, SectionHeader, Spinner, WideCard } from '@/ui'

export function Home() {
  const home = useHome()
  const nav = useNav()
  const slides = home.heroItems.map(item => {
    const title = displayTitle(item)
    return {
      title: title.length > 44 ? item.title?.english || title : title,
      uri: item.bannerImage ?? item.coverImage?.extraLarge ?? undefined,
      subtitle: [item.format, item.seasonYear, item.episodes ? item.episodes + ' episodes' : null].filter(Boolean).join(' · '),
      actionTitle: 'Details', onAction: () => openMedia(nav, item.id),
    }
  })
  const featured = slides.filter(slide => slide.uri && slide.title.length <= 44)
  const shelf = (title: string, items: AnimeMedia[], viewMore?: () => void) => items.length > 0 && (
    <>
      <SectionHeader title={title} onPress={viewMore} accessory={viewMore ? 'View more' : undefined} />
      <Rail>{items.slice(0, 12).map(item => (
        <PosterCard key={item.id} title={displayTitle(item)} uri={item.coverImage?.large}
          subtitle={[item.format, item.seasonYear].filter(Boolean).join(' · ')} onPress={() => openMedia(nav, item.id)} />
      ))}</Rail>
    </>
  )
  return (
    <Screen title="Saizen" transparent bleed onRefresh={home.retry} refreshing={home.loading}>
      {home.heroItems.length > 0 ? (
        <Hero slides={(featured.length ? featured : slides).slice(0, 5)} />
      ) : home.loading ? <Spinner /> : (
        <EmptyState symbol="wifi.exclamationmark" title="Couldn’t load Home" message="Check your connection and try again."
          action={<Button title="Retry" onPress={home.retry} />} />
      )}
      {home.showContinue && home.continueWatching.length > 0 && <>
        <SectionHeader title={home.incognito ? 'This session' : 'Continue Watching'} />
        <Rail height={204}>{home.continueWatching.map(item => {
          const point = getWatchProgress(item.anilistId, item.episode)
          const started = point && !point.completed && point.durationSec > 0 && point.positionSec > 0
          const left = started ? Math.max(1, Math.ceil((point.durationSec - point.positionSec) / 60)) : 0
          return (
            <WideCard key={item.anilistId} title={item.title} uri={item.cover}
              subtitle={['Episode ' + item.episode, started ? left + ' min left' : null].filter(Boolean).join(' · ')}
              progress={started ? point.positionSec / point.durationSec : undefined}
              onPress={() => void getPlaybackController().resume(item.anilistId, item.episode)} />
          )
        })}</Rail>
      </>}
      {!home.incognito && shelf(home.genreRailTitle, home.genrePicks)}
      {!home.incognito && shelf('Prequels & sequels', home.related.map(item => item.media))}
      {shelf('Trending now', home.trending, () => openSearch(nav, { sort: 'TRENDING_DESC' }))}
      {shelf(home.seasonLabel, home.seasonal, () => openSearch(nav, {
        season: home.seasonInfo.season, seasonYear: home.seasonInfo.year, sort: 'POPULARITY_DESC',
      }))}
      {shelf('All-time favourites', home.allTime, () => openSearch(nav, { sort: 'POPULARITY_DESC' }))}
    </Screen>
  )
}
