import { useMemo, useState } from 'react'
import type { AdultEpisode, AdultHomeSection, AdultSearchHit } from '@saizen/shared'
import {
  adultEpisodeLabel, adultEpisodeUrl, playAdultEpisode, saveAdultEpisode, useAdultHome, useAdultSearch, useAdultTitle,
} from '@/lib/app/adult'
import { ADULT_HOME_RAILS, adultHomeRailGenres, type AdultSearchFilters } from '@/lib/adult/genres'
import { adultHitImage, adultHitTitle, adultHitUrl, preferUnseenAdultHits } from '@/lib/adult/hits'
import { useNav, useParams, useSheetPayload, type Nav } from '@/nav/routes'
import { SplitRow } from '../SplitRow'
import {
  Button, Chip, ChipRow, DetailHeader, EmptyState, Hero, IconButton, PosterCard, PosterGrid, Rail, Row, Screen,
  SearchField, Section, SectionHeader, SheetScreen, Spinner, View, alert, toast, useTheme,
} from '@/ui'

const EPISODES_SHOWN = 50

function openTitle(nav: Nav, moduleId: string, hit: AdultSearchHit) {
  const showUrl = adultHitUrl(hit)
  if (showUrl) nav.push('AdultTitle', { moduleId, showUrl, title: adultHitTitle(hit), image: adultHitImage(hit) })
}

function ChooseSource() {
  const nav = useNav()
  return (
    <EmptyState symbol="flame.fill" title="Choose a source" message="Install and choose a source in Adult settings to browse."
      action={<Button title="Open Adult settings" variant="tinted" onPress={() => nav.push('AdultSettings')} />} />
  )
}

/** Rows named after a tag open a search for it. The others are orderings, which search can't show. */
function railTag(section: AdultHomeSection): string | undefined {
  return ADULT_HOME_RAILS.find(rail => rail.title === section.title && !rail.query.startsWith('order:'))?.query
}

export function AdultHome() {
  const nav = useNav()
  const home = useAdultHome()
  const { primaryId, primaryName, sections, heroSlides } = home
  const rails = useMemo(() => {
    const seen = new Set<string>()
    return sections.map(section => ({ section, hits: preferUnseenAdultHits(section.items ?? [], seen, 12) }))
      .filter(rail => rail.hits.length > 0)
  }, [sections])
  const hasHero = primaryId !== null && heroSlides.length > 0
  return (
    <Screen title="Adult" transparent bleed
      onRefresh={() => void home.reload({ force: true })} refreshing={home.refreshing}
      rightButtons={primaryId ? [{ id: 'search', symbol: 'magnifyingglass', accessibilityLabel: 'Search adult titles' }] : []}
      onButtonPress={() => nav.push('AdultSearch', undefined)}>
      {/* Clears the bar when there is no banner behind it. */}
      {!hasHero && <View layout={{ height: 100 }} />}
      {primaryId === null ? home.loading ? <Spinner /> : <ChooseSource /> : <>
        {hasHero && <Hero slides={heroSlides.slice(0, 5).map(hit => ({
          title: adultHitTitle(hit), subtitle: primaryName || undefined, uri: adultHitImage(hit),
          actionTitle: 'View episodes', onAction: () => openTitle(nav, primaryId, hit),
        }))} />}
        {rails.map(({ section, hits }, index) => {
          const genre = railTag(section)
          return (
            <View key={section.id ?? index}>
              <SectionHeader title={section.title ?? 'Browse'} accessory={genre ? 'View more' : undefined}
                onPress={genre ? () => nav.push('AdultSearch', { genre }) : undefined} />
              <Rail>{hits.map(hit => (
                <PosterCard key={adultHitUrl(hit)} title={adultHitTitle(hit)} uri={adultHitImage(hit)}
                  onPress={() => openTitle(nav, primaryId, hit)} />
              ))}</Rail>
            </View>
          )
        })}
        {rails.length === 0 && (home.loading ? <Spinner /> : home.error ? (
          <EmptyState symbol="wifi.exclamationmark" title={`Couldn’t load ${primaryName || 'this source'}`}
            message="Check your connection, or choose another source."
            action={<Button title="Try again" variant="tinted" onPress={() => void home.reload({ force: true })} />} />
        ) : (
          <EmptyState symbol="rectangle.stack" title="Nothing to browse here" message="This source has no front page. Search for a title instead."
            action={<Button title="Search" variant="tinted" onPress={() => nav.push('AdultSearch', undefined)} />} />
        ))}
        {!home.loading && (
          <View layout={{ marginTop: 28 }}>
            <Section>
              <Row title="Source" value={primaryName} chevron onPress={() => nav.push('AdultSettings')} />
            </Section>
          </View>
        )}
      </>}
    </Screen>
  )
}

type TagPayload = { options: string[]; selected: string[]; apply: (genres: string[]) => void }

export function AdultTags() {
  const nav = useNav()
  const { options, selected, apply } = useSheetPayload<TagPayload>()
  const [draft, setDraft] = useState(selected)
  const [find, setFind] = useState('')
  const shown = options.filter(tag => tag.toLowerCase().includes(find.trim().toLowerCase()))
  return (
    <SheetScreen title="Tags" onClose={() => nav.goBack()} confirmTitle="Apply" onConfirm={() => { apply(draft); nav.goBack() }}>
      <SearchField placeholder="Find a tag" value={find} onChange={setFind} onCancel={() => setFind('')} />
      {shown.length > 0 ? (
        <ChipRow wrap>
          {shown.map(tag => <Chip key={tag} title={tag} selected={draft.includes(tag)}
            onPress={() => setDraft(draft.includes(tag) ? draft.filter(item => item !== tag) : [...draft, tag])} />)}
        </ChipRow>
      ) : <EmptyState symbol="tag" title="No matching tags" message="Try a shorter word." />}
      {draft.length > 0 && <Button title="Clear tags" variant="plain" onPress={() => setDraft([])} />}
    </SheetScreen>
  )
}

export function AdultSearch() {
  const nav = useNav()
  const params = useParams<'AdultSearch'>()
  const search = useAdultSearch(params?.q, params?.genre)
  const { term, setTerm, filters, moduleId, runSearch } = search
  const submit = (text: string) => {
    setTerm(text)
    void runSearch(text, filters)
  }
  const applyTags = (genres: string[]) => {
    const next: AdultSearchFilters = { genres }
    search.setFilters(next)
    void runSearch(term, next)
  }
  const openTags = () => nav.push('AdultTags', {
    payload: { options: search.genreOptions, selected: filters.genres, apply: applyTags } satisfies TagPayload,
  })
  const suggested = [...new Set([...adultHomeRailGenres(search.genreOptions.map(name => ({ name }))), ...search.genreOptions])].slice(0, 10)
  if (!moduleId) return <Screen title="Adult search" largeTitle={false}><ChooseSource /></Screen>
  return (
    <Screen title="Adult search" largeTitle={false}>
      <View layout={{ flexDirection: 'row', alignItems: 'center', paddingRight: 16 }}>
        <View layout={{ flex: 1 }}>
          <SearchField placeholder="Title or keyword" value={term} onChange={setTerm} onSubmit={submit} onCancel={() => submit('')} />
        </View>
        <IconButton symbol="line.3.horizontal.decrease" variant="glass" layout={{ marginBottom: 14 }}
          accessibilityLabel={search.activeCount ? `Tags, ${search.activeCount} chosen` : 'Tags'} onPress={openTags} />
      </View>
      {search.chips.length > 0 && (
        <ChipRow>
          {search.chips.map(chip => <Chip key={chip.key} title={chip.label} selected onPress={() => search.removeChip(chip.key)} />)}
          <Chip title="Clear tags" clear onPress={search.clearFilters} />
        </ChipRow>
      )}
      {term.trim() !== search.lastQuery ? (
        <Row symbol="magnifyingglass" tone="accent" first title={term.trim() ? `Search for “${term.trim()}”` : 'Clear title'}
          onPress={() => submit(term)} />
      ) : search.loading ? <Spinner /> : search.error ? (
        <EmptyState symbol="wifi.exclamationmark" title="Couldn’t search" message="Check your connection, or choose another source."
          action={<Button title="Try again" variant="tinted" onPress={() => submit(term)} />} />
      ) : search.results.length > 0 ? <>
        <SectionHeader title="Results" accessory={String(search.results.length)} />
        <PosterGrid>
          {search.results.map((hit, index) => (
            <PosterCard key={adultHitUrl(hit) ?? index} title={adultHitTitle(hit)} uri={adultHitImage(hit)} width="100%"
              onPress={() => openTitle(nav, moduleId, hit)} />
          ))}
        </PosterGrid>
      </> : search.submitted ? (
        <EmptyState symbol="magnifyingglass" title="No matches" message="Try a different title or fewer tags." />
      ) : <>
        <SectionHeader title="Browse by tag" />
        <ChipRow wrap>
          {suggested.map(tag => <Chip key={tag} title={tag} onPress={() => applyTags([tag])} />)}
          <Chip title="All tags" clear onPress={openTags} />
        </ChipRow>
      </>}
    </Screen>
  )
}

export function AdultTitle() {
  const theme = useTheme()
  const { moduleId, showUrl, title: name = 'Untitled', image } = useParams<'AdultTitle'>()
  const { episodes, loading, error, reload } = useAdultTitle(moduleId, showUrl)
  const [busy, setBusy] = useState<string | null>(null)
  const [shown, setShown] = useState(EPISODES_SHOWN)

  const run = async (index: number, save: boolean) => {
    const episode = episodes[index]
    if (!episode || busy) return
    setBusy(`${save ? 'save' : 'play'}:${index}`)
    try {
      if (save) {
        await saveAdultEpisode({ moduleId, showUrl, title: name, episode, index })
        toast(`Downloading ${adultEpisodeLabel(episode, index)}`)
      } else await playAdultEpisode({ moduleId, title: name, episode, index })
    } catch (e) {
      await alert(save ? 'Couldn’t start the download' : 'Couldn’t play this episode', e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(null)
    }
  }

  const row = (episode: AdultEpisode, index: number) => {
    const label = adultEpisodeLabel(episode, index)
    return (
      <SplitRow key={adultEpisodeUrl(episode) ?? index} first={index === 0} symbol="play.fill" title={label}
        subtitle={busy === `play:${index}` ? 'Opening…' : undefined} accessibilityLabel={`Play ${label}`}
        disabled={busy !== null && !busy.endsWith(`:${index}`)} onPress={() => void run(index, false)}
        accessory={busy === `save:${index}` ? <View layout={{ width: 40 }}><Spinner /></View> :
          <IconButton symbol="arrow.down.circle" variant="plain" size={40} color={theme.accent} disabled={busy !== null}
            accessibilityLabel={`Download ${label}`} onPress={() => void run(index, true)} />} />
    )
  }

  return (
    <Screen title={name} transparent bleed>
      <DetailHeader title={name} uri={image}
        subtitle={episodes.length ? `${episodes.length} episode${episodes.length === 1 ? '' : 's'}` : undefined}
        actions={episodes.length > 0 ? (
          <Button variant="primary" symbol="play.fill" title={`Play ${adultEpisodeLabel(episodes[0]!, 0)}`} layout={{ flex: 1 }}
            loading={busy === 'play:0'} disabled={busy !== null} onPress={() => void run(0, false)} />
        ) : undefined} />
      {loading ? <Spinner /> : error ? (
        <EmptyState symbol="wifi.exclamationmark" title="Couldn’t load episodes" message="Check your connection and try again."
          action={<Button title="Try again" variant="tinted" onPress={() => void reload()} />} />
      ) : episodes.length === 0 ? (
        <EmptyState symbol="film" title="No episodes here" message="This source doesn’t list any for this title."
          action={<Button title="Check again" variant="tinted" onPress={() => void reload()} />} />
      ) : <>
        <Section header="Episodes">{episodes.slice(0, shown).map(row)}</Section>
        {shown < episodes.length && (
          <View layout={{ marginHorizontal: 16, marginBottom: 20 }}>
            <Button title="Show more episodes" variant="secondary" onPress={() => setShown(shown + EPISODES_SHOWN)} />
          </View>
        )}
      </>}
    </Screen>
  )
}
