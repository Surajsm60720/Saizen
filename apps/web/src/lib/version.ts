import generatedChangelog from './changelog.generated.json'

/** App marketing version — keep in sync with iOS MARKETING_VERSION. */
export const APP_VERSION = '1.6.0'
export const APP_VERSION_LABEL = `v${APP_VERSION}`

export type ChangelogEntry = {
  version: string
  date: string
  title: string
  highlights: string[]
}

export const CHANGELOG: ChangelogEntry[] = generatedChangelog as ChangelogEntry[]
