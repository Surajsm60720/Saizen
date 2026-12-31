import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Search, SearchFilters } from './Search'
import { Home } from './Home'
import { Schedule } from './Schedule'
import { Stub } from '@/nav/Stub'

export const routes: RouteDef[] = [
  { name: 'Home', component: Home, options: screenOptions({ title: 'Home' }) },
  { name: 'Search', component: Search, options: screenOptions({ title: 'Search' }) },
  { name: 'Schedule', component: Schedule, options: screenOptions({ title: 'Schedule' }) },
  { name: 'Character', component: Stub, options: screenOptions({ title: 'Character' }) },
  { name: 'Staff', component: Stub, options: screenOptions({ title: 'Staff' }) },
  { name: 'Manga', component: Stub, options: screenOptions({ title: 'Manga' }) },
  { name: 'SearchFilters', component: SearchFilters, sheet: true, options: sheetOptions({ title: 'Filters' }) },
]
