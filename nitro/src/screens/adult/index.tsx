import type { RouteDef } from '@/nav/routes'
import { screenOptions, sheetOptions } from '@/ui'
import { AdultSettings } from './AdultSettings'
import { AdultHome, AdultSearch, AdultTags, AdultTitle } from './Browse'

export const routes: RouteDef[] = [
  { name: 'AdultHome', component: AdultHome, options: screenOptions({ title: 'Adult' }) },
  { name: 'AdultSearch', component: AdultSearch, options: screenOptions({ title: 'Adult search' }) },
  { name: 'AdultTitle', component: AdultTitle, options: screenOptions({ title: 'Title' }) },
  { name: 'AdultSettings', component: AdultSettings, options: screenOptions({ title: 'Adult content' }) },
  { name: 'AdultTags', component: AdultTags, sheet: true, options: sheetOptions({ title: 'Tags' }) },
]
