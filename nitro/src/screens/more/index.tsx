import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { Accounts } from './Accounts'
import { Appearance } from './Appearance'
import { Changelog } from './Changelog'
import { Downloads } from './Downloads'
import { ModuleAdd, ModuleFilters, Modules } from './Modules'
import { PlaybackSettings } from './PlaybackSettings'
import { Settings } from './Settings'

export const routes: RouteDef[] = [
  { name: 'Settings', component: Settings, options: screenOptions({ title: 'Settings' }) },
  { name: 'Accounts', component: Accounts, options: screenOptions({ title: 'Accounts & sync' }) },
  { name: 'PlaybackSettings', component: PlaybackSettings, options: screenOptions({ title: 'Playback & progress' }) },
  { name: 'Downloads', component: Downloads, options: screenOptions({ title: 'Downloads' }) },
  { name: 'Modules', component: Modules, options: screenOptions({ title: 'Modules' }) },
  { name: 'Appearance', component: Appearance, options: screenOptions({ title: 'Appearance' }) },
  { name: 'Changelog', component: Changelog, options: screenOptions({ title: 'Changelog' }) },
  { name: 'ModuleFilters', component: ModuleFilters, sheet: true, options: sheetOptions({ title: 'Filters', detents: [0.6, 1], grabber: true }) },
  { name: 'ModuleAdd', component: ModuleAdd, sheet: true, options: sheetOptions({ title: 'Add from address' }) },
]
