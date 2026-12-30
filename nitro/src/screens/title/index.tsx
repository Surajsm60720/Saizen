import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Stub } from '@/nav/Stub'

export const routes: RouteDef[] = [
  { name: 'Anime', component: Stub, options: screenOptions({ title: 'Anime' }) },
  { name: 'Sources', component: Stub, sheet: true, options: sheetOptions({ title: 'Sources' }) },
  { name: 'ListEdit', component: Stub, sheet: true, options: sheetOptions({ title: 'ListEdit' }) },
  { name: 'Collections', component: Stub, sheet: true, options: sheetOptions({ title: 'Collections' }) },
  { name: 'DownloadPicker', component: Stub, sheet: true, options: sheetOptions({ title: 'DownloadPicker' }) },
]
