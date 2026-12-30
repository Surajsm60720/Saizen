import { beforeEach, describe, expect, test } from 'bun:test'
import { createMemoryBindings, installHost, resetHostForTests } from '../../src/host/install'
import { isAdultModeOn, setAdultMode } from '../../src/lib/privacy/adult'
import {
  clearIncognitoSession,
  isIncognitoMode,
  setIncognitoMode
} from '../../src/lib/privacy/incognito'
import { listContinueWatching, recordContinueWatching } from '../../src/lib/watch/continue'
import { getWatchProgress, updateWatchProgress } from '../../src/lib/watch/progress'
import { readCollections, saveCollections } from '../../src/lib/watch/collections'
import { getWatchSettings, setWatchSettings } from '../../src/lib/watch/settings'

const media = {
  id: 21,
  title: { romaji: 'Test Show' },
  coverImage: { large: null },
  episodes: 12,
  relations: { edges: [] }
}

describe('incognito isolation', () => {
  beforeEach(() => {
    resetHostForTests()
    installHost(createMemoryBindings())
    setAdultMode(false)
    setIncognitoMode(false)
    clearIncognitoSession()
  })

  test('incognito writes progress and continue only to sessionStorage', () => {
    updateWatchProgress({
      anilistId: 21,
      episode: 1,
      positionSec: 40,
      durationSec: 1400,
      manual: true
    })
    expect(localStorage.getItem('saizen:watch-progress')).toBeTruthy()

    setIncognitoMode(true)
    updateWatchProgress({
      anilistId: 21,
      episode: 2,
      positionSec: 50,
      durationSec: 1400,
      manual: true
    })
    recordContinueWatching(media, 2)

    expect(getWatchProgress(21, 2)?.episode).toBe(2)
    expect(listContinueWatching()[0]?.episode).toBe(2)
    expect(sessionStorage.getItem('saizen:incognito-watch-progress')).toBeTruthy()
    expect(sessionStorage.getItem('saizen:incognito-continue')).toBeTruthy()

    const diskProgress = JSON.parse(localStorage.getItem('saizen:watch-progress') ?? '{}') as Record<string, { episode: number }>
    expect(Object.values(diskProgress).some((row) => row.episode === 2)).toBe(false)
    expect(localStorage.getItem('saizen:continue')).toBeNull()
  })

  test('leaving incognito clears the session rail and progress', () => {
    setIncognitoMode(true)
    recordContinueWatching(media, 3)
    updateWatchProgress({
      anilistId: 21,
      episode: 3,
      positionSec: 10,
      durationSec: 1400,
      manual: true
    })
    setIncognitoMode(false)
    expect(sessionStorage.getItem('saizen:incognito-continue')).toBeNull()
    expect(sessionStorage.getItem('saizen:incognito-watch-progress')).toBeNull()
    expect(isIncognitoMode()).toBe(false)
  })
})

describe('adult and incognito transitions', () => {
  beforeEach(() => {
    resetHostForTests()
    installHost(createMemoryBindings())
    localStorage.clear()
    sessionStorage.clear()
  })

  test('first adult enable primes incognito once', () => {
    expect(isAdultModeOn()).toBe(false)
    setAdultMode(true)
    expect(isAdultModeOn()).toBe(true)
    expect(isIncognitoMode()).toBe(true)
    setIncognitoMode(false)
    setAdultMode(false)
    setAdultMode(true)
    expect(isIncognitoMode()).toBe(false)
  })

  test('turning adult mode off also turns incognito off and hides adult surfaces', () => {
    setAdultMode(true)
    expect(isIncognitoMode()).toBe(true)
    setAdultMode(false)
    expect(isAdultModeOn()).toBe(false)
    expect(isIncognitoMode()).toBe(false)
  })
})

describe('collections and settings persistence', () => {
  beforeEach(() => {
    resetHostForTests()
    installHost(createMemoryBindings())
  })

  test('collections round-trip through localStorage', () => {
    saveCollections([{ name: 'Weekend', items: [{ id: 3, title: 'Example' }] }])
    expect(readCollections()).toEqual([{ name: 'Weekend', items: [{ id: 3, title: 'Example' }] }])
  })

  test('watch settings persist across a host reinstall with the same store', () => {
    const bindings = createMemoryBindings()
    resetHostForTests()
    installHost(bindings)
    setWatchSettings({ autoplayNext: true, lowData: true })
    resetHostForTests()
    installHost(bindings)
    const settings = getWatchSettings()
    expect(settings.autoplayNext).toBe(true)
    expect(settings.lowData).toBe(true)
  })
})
