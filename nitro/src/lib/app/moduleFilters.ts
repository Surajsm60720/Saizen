import { useSyncExternalStore } from 'react'
import type { ModulesScope } from './modules'

/** Filters shared by the Modules screen and its filter sheet. Kept per scope so adult and normal never mix. */
export type ModuleFilterState = {
  enabledOnly: boolean
  streamType: string
  quality: string
  language: string
  workingOnly: boolean
  testQuery: string
}

const DEFAULT_TEST: Record<ModulesScope, string> = { sfw: "Frieren: Beyond Journey's End", nsfw: 'Overflow' }

export function defaultModuleFilters(scope: ModulesScope): ModuleFilterState {
  return { enabledOnly: false, streamType: 'all', quality: 'all', language: 'all', workingOnly: false, testQuery: DEFAULT_TEST[scope] }
}

const state: Record<ModulesScope, ModuleFilterState> = {
  sfw: defaultModuleFilters('sfw'),
  nsfw: defaultModuleFilters('nsfw')
}
const listeners = new Set<() => void>()

export function getModuleFilters(scope: ModulesScope): ModuleFilterState {
  return state[scope]
}

export function setModuleFilters(scope: ModulesScope, patch: Partial<ModuleFilterState>) {
  state[scope] = { ...state[scope], ...patch }
  for (const listener of listeners) listener()
}

/** Clears the list filters. The test title stays. */
export function resetModuleFilters(scope: ModulesScope) {
  setModuleFilters(scope, { ...defaultModuleFilters(scope), testQuery: state[scope].testQuery })
}

export function subscribeModuleFilters(listener: () => void): () => void {
  listeners.add(listener)
  return () => {
    listeners.delete(listener)
  }
}

export function useModuleFilters(scope: ModulesScope): ModuleFilterState {
  return useSyncExternalStore(subscribeModuleFilters, () => state[scope], () => state[scope])
}
