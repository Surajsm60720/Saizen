import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Anime, Sources } from './Anime'
import { Stub } from '@/nav/Stub'

export const routes: RouteDef[] = [
  { name: 'Anime', component: Anime, options: screenOptions({ title: 'Anime' }) },
  { name: 'Sources', component: Sources, sheet: true, options: sheetOptions({ title: 'Sources' }) },
  { name: 'ListEdit', component: Stub, sheet: true, options: sheetOptions({ title: 'ListEdit' }) },
  { name: 'Collections', component: Stub, sheet: true, options: sheetOptions({ title: 'Collections' }) },
  { name: 'DownloadPicker', component: Stub, sheet: true, options: sheetOptions({ title: 'DownloadPicker' }) },
]
