import assert from 'node:assert/strict'
import { test } from 'node:test'
import { fetchAniZipEpisodes } from './episodes.ts'

test('specials do not overwrite the same numbered episode or extend the season', async (t) => {
  t.mock.method(globalThis, 'fetch', async () => Response.json({
    episodes: {
      '8': { episodeNumber: 8, title: { en: 'Main episode' }, image: 'regular.jpg' },
      S8: { episodeNumber: 8, episode: 'S8', title: 'Special' },
      S99: { episodeNumber: 99, title: 'Bonus' }
    }
  }))
  const bundle = await fetchAniZipEpisodes(42)
  assert.equal(bundle.episodes.get(8)?.title, 'Main episode')
  assert.equal(bundle.episodes.get(8)?.thumbnail, 'regular.jpg')
  assert.equal(bundle.episodeCount, 8)
})
