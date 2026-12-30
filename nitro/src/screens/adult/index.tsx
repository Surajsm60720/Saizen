import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Stub } from '@/nav/Stub'

export const routes: RouteDef[] = [
  { name: 'AdultHome', component: Stub, options: screenOptions({ title: 'AdultHome' }) },
  { name: 'AdultSearch', component: Stub, options: screenOptions({ title: 'AdultSearch' }) },
  { name: 'AdultTitle', component: Stub, options: screenOptions({ title: 'AdultTitle' }) },
  { name: 'AdultSettings', component: Stub, options: screenOptions({ title: 'AdultSettings' }) },
  { name: 'AdultTags', component: Stub, sheet: true, options: sheetOptions({ title: 'AdultTags' }) },
]
