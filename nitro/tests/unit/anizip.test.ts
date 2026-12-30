import { expect, test } from 'bun:test'
import { fetchAniZipEpisodes } from '../../src/lib/anizip/episodes'

test('specials do not overwrite the same numbered episode or extend the season', async () => {
  const original = globalThis.fetch
  globalThis.fetch = (async () =>
    Response.json({
      episodes: {
        '8': { episodeNumber: 8, title: { en: 'Main episode' }, image: 'regular.jpg' },
        S8: { episodeNumber: 8, episode: 'S8', title: 'Special' },
        S99: { episodeNumber: 99, title: 'Bonus' }
      }
    })) as typeof fetch
  try {
    const bundle = await fetchAniZipEpisodes(42)
    expect(bundle.episodes.get(8)?.title).toBe('Main episode')
    expect(bundle.episodes.get(8)?.thumbnail).toBe('regular.jpg')
    expect(bundle.episodeCount).toBe(8)
  } finally {
    globalThis.fetch = original
  }
})
