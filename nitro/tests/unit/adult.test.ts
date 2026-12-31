import { beforeEach, describe, expect, test } from 'bun:test'
import { adultErrorMessage, loadAdultHome, playAdultEpisode, saveAdultEpisode, searchAdultTitles } from '@/lib/app/adult'
import { ADULT_HOME_RAILS, FALLBACK_ADULT_GENRES, adultGenreCatalog, buildAdultSearchQuery, isBlockedAdultText } from '@/lib/adult/genres'
import { getAdultPrimaryModuleId, setAdultMode, setAdultPrimaryModuleId } from '@/lib/privacy/adult'
import { setDownloadSettings } from '@/lib/downloads/settings'
import { createFakeCore, installTestApp, sampleCandidate, type FakeCore } from '../helpers'

const module = (id: string, enabled = true, nsfw = true) => ({ id, name: `Fixture ${id}`, scriptUrl: `https://example.org/${id}.js`, enabled, nsfw, order: 0 })
const hit = (n: number, title = `Placeholder ${n}`) => ({ title, url: `https://example.org/show/${n}`, image: `https://example.org/${n}.jpg` })
let core: FakeCore
let modules = [module('one'), module('two')]

beforeEach(async () => {
  modules = [module('one'), module('two')]
  core = (await installTestApp(createFakeCore({
    'SaizenModules.listModules': () => ({ modules }),
    'SaizenModules.browseAdultHome': () => ({ sections: [{ title: 'Vanilla', items: [hit(1), hit(2, 'School Girls'), { ...hit(6), url: 'https://example.org/%E3%83%AD%E3%83%AA/6' }] }, { title: 'Loli', items: [hit(3)] }], genres: [] }),
    'SaizenModules.searchAdult': () => ({ results: [hit(4), hit(5, 'Shotacon')] }),
    'SaizenModules.adultExtractStreams': () => ({ candidates: [sampleCandidate({ quality: '1080p' }), sampleCandidate({ url: 'https://cdn.example/720.m3u8', quality: '720p' })] }),
  })))!
  setAdultMode(true)
  setAdultPrimaryModuleId(null)
})

describe('adult browsing', () => {
  test('content about minors is dropped from tags, rows, results and searches', async () => {
    for (const text of ['Loli', 'lolicon', 'Shota', 'School Girl', 'schoolgirls', 'High School Girl', 'Underage', 'Teen', 'Teenager', 'Under-aged', 'Toddlercon', 'Childlike', 'Little Girl', 'Middle School', 'JK', 'Joshi Kousei', 'ロリ', 'https://example.org/tag/loli_x']) expect(isBlockedAdultText(text)).toBe(true)
    for (const text of ['Romance', 'Childhood friend', 'Office Ladies', 'Teacher', 'Lollipop', 'High School DxD', 'Canteen']) expect(isBlockedAdultText(text)).toBe(false)
    expect([...FALLBACK_ADULT_GENRES, ...ADULT_HOME_RAILS.map((rail) => rail.title)].filter(isBlockedAdultText)).toEqual([])
    expect(adultGenreCatalog([{ name: 'Loli' }, { name: 'Drama' }])).toEqual(['Drama'])
    expect(buildAdultSearchQuery('loli', { genres: [] })).toBe('')
    const home = await loadAdultHome({ force: true })
    expect(home.sections.map((s) => [s.title, s.items?.length])).toEqual([['Vanilla', 1]])
    expect((await searchAdultTitles('placeholder', { genres: [] })).map((h) => h.title)).toEqual(['Placeholder 4'])
  })
  test('a source that was turned off is replaced by one that is on', async () => {
    setAdultPrimaryModuleId('one')
    modules = [module('one', false), module('two')]
    expect((await loadAdultHome({ force: true })).primaryName).toBe('Fixture two')
    expect(getAdultPrimaryModuleId()).toBe('two')
  })
  test('errors read as plain advice', () => {
    expect(adultErrorMessage('This source has no video for the episode right now.')).toContain('no video')
    expect(adultErrorMessage('The Internet connection appears to be offline.')).toBe('Check your connection and try again.')
    expect(adultErrorMessage("TypeError: undefined is not an object")).toBe('The source returned an error. Try again, or choose another source.')
  })
  test('without an adult source nothing is requested', async () => {
    modules = [module('one', true, false)]
    expect((await loadAdultHome({ force: true })).primaryId).toBeNull()
    expect(core.calls.some((call) => call.method === 'browseAdultHome')).toBe(false)
  })
  test('playing is always private, and saving uses the chosen quality', async () => {
    const episode = { url: 'https://example.org/ep/1', number: 1 }
    await playAdultEpisode({ moduleId: 'one', title: 'Placeholder', episode, index: 0 })
    expect(core.calls.find((call) => call.method === 'playStream')?.args.isIncognito).toBe(true)
    await setDownloadSettings({ preferredQuality: '720p' })
    await saveAdultEpisode({ moduleId: 'one', showUrl: 'https://example.org/show/1', title: 'Placeholder', episode, index: 0 })
    const saved = core.calls.find((call) => call.method === 'enqueueDownload' || call.method === 'enqueue')?.args
    expect(saved).toMatchObject({ resolution: '720p', isAdult: true })
  })
})
