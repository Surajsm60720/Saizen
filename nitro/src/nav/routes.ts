import type { ComponentType } from 'react'
import { useNavigation, useRoute, type StackNavigationOptions, type StackNavigationProp } from 'nitro-ui-navigation'
import type { AnimeSearchFilters } from '@/lib/anilist'

/** Params for a sheet. Each feature narrows `payload` to its own type. */
export type SheetParams<T = unknown> = { payload: T }

export type Routes = {
  HomeTab: undefined
  SearchTab: undefined
  ScheduleTab: undefined
  AdultTab: undefined
  MoreTab: undefined

  Home: undefined
  Search: undefined
  Schedule: undefined
  Character: { id: number; from?: number }
  Staff: { id: number; from?: number }
  Manga: { id: number; from?: number }
  SearchFilters: SheetParams

  Anime: { id: number }
  Sources: undefined
  ListEdit: SheetParams
  Collections: SheetParams
  DownloadPicker: SheetParams

  Settings: undefined
  Accounts: undefined
  PlaybackSettings: undefined
  Downloads: undefined
  Modules: { adult?: boolean } | undefined
  ModuleFilters: SheetParams
  ModuleAdd: SheetParams
  Appearance: undefined
  Changelog: undefined

  AdultHome: undefined
  AdultSearch: { q?: string; genre?: string } | undefined
  AdultTags: SheetParams
  AdultTitle: { moduleId: string; showUrl: string; title?: string; image?: string }
  AdultSettings: undefined

  NotFound: undefined
}

export type RouteName = keyof Routes
export type Nav = StackNavigationProp<Routes>

export interface RouteDef {
  name: RouteName
  component: ComponentType<any>
  options?: StackNavigationOptions
  /** Presented as a modal sheet. */
  sheet?: boolean
}

export function useNav(): Nav {
  return useNavigation<Nav>()
}

export function useParams<K extends RouteName>(): Routes[K] {
  return useRoute().params as Routes[K]
}

export function useSheetPayload<T>(): T {
  return (useRoute().params as SheetParams<T>).payload
}

export function openMedia(nav: Nav, id: number, type?: string | null, from?: number) {
  if (type === 'MANGA' || type === 'NOVEL' || type === 'ONE_SHOT') nav.push('Manga', { id, from })
  else nav.push('Anime', { id })
}

type PresetListener = (preset: Partial<AnimeSearchFilters>) => void
let pendingPreset: Partial<AnimeSearchFilters> | null = null
const presetListeners = new Set<PresetListener>()

/** Switches to Search and applies a filter preset. */
export function openSearch(nav: Nav, preset?: Partial<AnimeSearchFilters>) {
  if (preset) {
    if (presetListeners.size) presetListeners.forEach((l) => l(preset))
    else pendingPreset = preset
  }
  (nav as any).navigate('SearchTab', { screen: 'Search', pop: true })
}

export function subscribeSearchPreset(listener: PresetListener): () => void {
  presetListeners.add(listener)
  if (pendingPreset) {
    const preset = pendingPreset
    pendingPreset = null
    listener(preset)
  }
  return () => {
    presetListeners.delete(listener)
  }
}
