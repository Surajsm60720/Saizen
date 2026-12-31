import { useEffect, useState } from 'react'
import {
  DEFAULT_SEARCH_FILTERS, MEDIA_FORMAT_OPTIONS, MEDIA_SORT_OPTIONS, MEDIA_STATUS_OPTIONS, SEASON_OPTIONS,
  displayTitle, fetchAniListGenres, searchYearOptions, type AnimeMedia, type AnimeSearchFilters,
} from '@/lib/anilist'
import { LIST_ERROR, useSearch } from '@/lib/app/useSearch'
import { openMedia, subscribeSearchPreset, useNav, useSheetPayload } from '@/nav/routes'
import {
  Button, Chip, ChipRow, EmptyState, IconButton, PickerRow, Row, Screen, SearchField, Section, SectionHeader,
  SheetScreen, Spinner, Thumbnail, View,
} from '@/ui'

type FilterPayload = {
  filters: AnimeSearchFilters
  signedIn: boolean
  apply: (filters: AnimeSearchFilters) => void
}

const genres = ['Action', 'Adventure', 'Comedy', 'Drama', 'Fantasy', 'Horror', 'Mystery', 'Romance', 'Sci-Fi', 'Slice of Life', 'Sports', 'Thriller']
const any = { value: '', label: 'Any' }

export function SearchFilters() {
  const nav = useNav()
  const { filters, signedIn, apply } = useSheetPayload<FilterPayload>()
  const [draft, setDraft] = useState(filters)
  const [options, setOptions] = useState(genres)
  useEffect(() => {
    let active = true
    void fetchAniListGenres().then(items => {
      if (active && items.length) setOptions(items.filter(g => g !== 'Hentai'))
    }).catch(() => {})
    return () => { active = false }
  }, [])
  return (
    <SheetScreen title="Filters" onClose={() => nav.goBack()} confirmTitle="Apply"
      onConfirm={() => { apply(draft); nav.goBack() }}>
      <SectionHeader title="Genres" />
      <ChipRow wrap>
        {options.map(genre => (
          <Chip key={genre} title={genre} selected={draft.genres.includes(genre)} onPress={() => {
            const next = draft.genres.includes(genre) ? draft.genres.filter(g => g !== genre) : [...draft.genres, genre]
            setDraft({ ...draft, genres: next })
          }} />
        ))}
      </ChipRow>
      <Section>
        <PickerRow title="Year" options={[any, ...searchYearOptions().map(String)]} value={String(draft.seasonYear ?? '')}
          onChange={value => setDraft({ ...draft, seasonYear: Number(value) || null })} />
        <PickerRow title="Season" options={[any, ...SEASON_OPTIONS]} value={draft.season ?? ''}
          onChange={value => setDraft({ ...draft, season: (value || null) as AnimeSearchFilters['season'] })} />
        <PickerRow title="Format" options={[any, ...MEDIA_FORMAT_OPTIONS]} value={draft.format ?? ''}
          onChange={value => setDraft({ ...draft, format: (value || null) as AnimeSearchFilters['format'] })} />
        <PickerRow title="Status" options={[any, ...MEDIA_STATUS_OPTIONS]} value={draft.status ?? ''}
          onChange={value => setDraft({ ...draft, status: (value || null) as AnimeSearchFilters['status'] })} />
        <PickerRow title="Sort" options={MEDIA_SORT_OPTIONS} value={draft.sort}
          onChange={value => setDraft({ ...draft, sort: value as AnimeSearchFilters['sort'] })} />
        {signedIn && (
          <PickerRow title="My list" value={draft.listMembership}
            options={[{ value: 'any', label: 'Any' }, { value: 'in', label: 'In my list' }, { value: 'out', label: 'Not in my list' }]}
            onChange={value => setDraft({ ...draft, listMembership: value as AnimeSearchFilters['listMembership'] })} />
        )}
      </Section>
      <Button title="Clear filters" variant="plain" onPress={() => setDraft(DEFAULT_SEARCH_FILTERS)} />
    </SheetScreen>
  )
}

export function Search() {
  const nav = useNav()
  const search = useSearch()
  const { runSearch, setTerm, applyFilters } = search
  useEffect(() => subscribeSearchPreset(preset => {
    setTerm('')
    applyFilters({ ...DEFAULT_SEARCH_FILTERS, ...preset }, '')
  }), [setTerm, applyFilters])
  const submit = (term: string) => {
    setTerm(term)
    void runSearch(term, search.filters)
  }
  const rows = (media: AnimeMedia[]) => media.map(item => (
    <Row key={item.id} title={displayTitle(item)} chevron separatorInset={76}
      subtitle={[item.format?.replace('_', ' '), item.seasonYear, item.episodes ? item.episodes + ' episodes' : null,
        item.averageScore ? item.averageScore + '%' : null].filter(Boolean).join(' · ')}
      leading={<Thumbnail uri={item.coverImage?.large} />} onPress={() => openMedia(nav, item.id)} />
  ))
  return (
    <Screen title="Search" largeTitle={false}>
      <View layout={{ flexDirection: 'row', alignItems: 'center', paddingRight: 16 }}>
        <View layout={{ flex: 1 }}>
          <SearchField placeholder="Title or keyword" value={search.term} onChange={setTerm} onSubmit={submit}
            onCancel={() => submit('')} />
        </View>
        <IconButton symbol="line.3.horizontal.decrease" variant="glass" accessibilityLabel="Filters"
          layout={{ marginBottom: 14 }} onPress={() => nav.push('SearchFilters', {
            payload: { filters: search.filters, signedIn: search.listOn, apply: applyFilters } satisfies FilterPayload,
          })} />
      </View>
      {search.chips.length > 0 && (
        <ChipRow>
          {search.chips.map(chip => <Chip key={chip.key} title={chip.label} selected onPress={() => search.removeChip(chip.key)} />)}
          <Chip title="Clear filters" clear onPress={search.clearFilters} />
        </ChipRow>
      )}
      {search.term.trim() !== search.lastQuery ? (
        <>
          <Row symbol="magnifyingglass" tone="accent" first title={search.term.trim() ? 'Search for “' + search.term.trim() + '”' : 'Clear title'}
            onPress={() => submit(search.term)} />
          {search.suggestions.length > 0 && <SectionHeader title="From trending" />}
          {rows(search.suggestions)}
        </>
      ) : search.loading ? <Spinner /> : search.error ? (
        <EmptyState symbol="wifi.exclamationmark" title="Search unavailable" message={search.error === LIST_ERROR ? LIST_ERROR : 'Check your connection and try again.'}
          action={<Button title="Retry" onPress={() => submit(search.term)} />} />
      ) : search.submitted ? (
        <>
          {search.results.length > 0 ? <><SectionHeader title="Results" />{rows(search.results)}</> :
            <EmptyState symbol="magnifyingglass" title="No matches" message="Try a different title or change your filters." />}
          {search.hasNextPage && <Button title="Load more" loading={search.loadingMore} variant="tinted"
            layout={{ margin: 16 }} onPress={search.loadMore} />}
        </>
      ) : (
        <>
          <SectionHeader title="Explore by genre" />
          <ChipRow wrap>
            {genres.map(genre => <Chip key={genre} title={genre} onPress={() => applyFilters({ ...DEFAULT_SEARCH_FILTERS, genres: [genre] })} />)}
          </ChipRow>
        </>
      )}
    </Screen>
  )
}
