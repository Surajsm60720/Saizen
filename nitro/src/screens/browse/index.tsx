import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Stub } from '@/nav/Stub'

export const routes: RouteDef[] = [
  { name: 'Home', component: Stub, options: screenOptions({ title: 'Home' }) },
  { name: 'Search', component: Stub, options: screenOptions({ title: 'Search' }) },
  { name: 'Schedule', component: Stub, options: screenOptions({ title: 'Schedule' }) },
  { name: 'Character', component: Stub, options: screenOptions({ title: 'Character' }) },
  { name: 'Staff', component: Stub, options: screenOptions({ title: 'Staff' }) },
  { name: 'Manga', component: Stub, options: screenOptions({ title: 'Manga' }) },
  { name: 'SearchFilters', component: Stub, sheet: true, options: sheetOptions({ title: 'SearchFilters' }) },
]
