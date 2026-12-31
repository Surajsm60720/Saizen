import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Anime } from './Anime'
import { Collections, DownloadPicker, ListEdit, Sources } from './sheets'

export const routes: RouteDef[] = [
  { name: 'Anime', component: Anime, options: screenOptions({ title: 'Anime' }) },
  { name: 'Sources', component: Sources, sheet: true, options: sheetOptions({ title: 'Sources', detents: [0.6, 1], grabber: true }) },
  { name: 'ListEdit', component: ListEdit, sheet: true, options: sheetOptions({ title: 'Your list', detents: [0.7, 1], grabber: true }) },
  { name: 'Collections', component: Collections, sheet: true, options: sheetOptions({ title: 'Collections', detents: [0.6, 1], grabber: true }) },
  { name: 'DownloadPicker', component: DownloadPicker, sheet: true, options: sheetOptions({ title: 'Download episodes' }) },
]
