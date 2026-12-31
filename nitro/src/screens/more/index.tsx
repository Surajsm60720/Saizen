import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Accounts } from './Accounts'
import { ModuleAdd, Modules } from './Modules'
import { Settings } from './Settings'
import { Stub } from '@/nav/Stub'

export const routes: RouteDef[] = [
  { name: 'Settings', component: Settings, options: screenOptions({ title: 'Settings' }) },
  { name: 'Accounts', component: Accounts, options: screenOptions({ title: 'Accounts & sync' }) },
  { name: 'PlaybackSettings', component: Stub, options: screenOptions({ title: 'PlaybackSettings' }) },
  { name: 'Downloads', component: Stub, options: screenOptions({ title: 'Downloads' }) },
  { name: 'Modules', component: Modules, options: screenOptions({ title: 'Modules' }) },
  { name: 'Appearance', component: Stub, options: screenOptions({ title: 'Appearance' }) },
  { name: 'Changelog', component: Stub, options: screenOptions({ title: 'Changelog' }) },
  { name: 'ModuleFilters', component: Stub, sheet: true, options: sheetOptions({ title: 'ModuleFilters' }) },
  { name: 'ModuleAdd', component: ModuleAdd, sheet: true, options: sheetOptions({ title: 'Add source' }) },
]
