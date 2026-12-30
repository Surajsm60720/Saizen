import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Stub } from '@/nav/Stub'

export const routes: RouteDef[] = [
  { name: 'Settings', component: Stub, options: screenOptions({ title: 'Settings' }) },
  { name: 'Accounts', component: Stub, options: screenOptions({ title: 'Accounts' }) },
  { name: 'PlaybackSettings', component: Stub, options: screenOptions({ title: 'PlaybackSettings' }) },
  { name: 'Downloads', component: Stub, options: screenOptions({ title: 'Downloads' }) },
  { name: 'Modules', component: Stub, options: screenOptions({ title: 'Modules' }) },
  { name: 'Appearance', component: Stub, options: screenOptions({ title: 'Appearance' }) },
  { name: 'Changelog', component: Stub, options: screenOptions({ title: 'Changelog' }) },
  { name: 'ModuleFilters', component: Stub, sheet: true, options: sheetOptions({ title: 'ModuleFilters' }) },
  { name: 'ModuleAdd', component: Stub, sheet: true, options: sheetOptions({ title: 'ModuleAdd' }) },
]
