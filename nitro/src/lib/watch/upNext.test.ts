import { test } from 'node:test'
import assert from 'node:assert/strict'
import { sequelChoices, nextSavedEpisode } from './upNext.ts'

test('a franchise branch keeps each released sequel and excludes recaps and unreleased titles', () => {
  const edges = [1, 2, 3, 4, 2].map(id => ({
    relationType: id === 3 ? 'SUMMARY' : 'SEQUEL',
    node: { id, type: 'ANIME', title: { romaji: String(id) }, status: id === 4 ? 'NOT_YET_RELEASED' : 'FINISHED' }
  }))
  assert.deepEqual(sequelChoices(edges).map(item => item.id), [1, 2])
})

test('offline playback does not skip a missing episode or cross series', () => {
  const items = [{ mediaId: 3, episode: 2 }, { mediaId: 4, episode: 3 }, { mediaId: 3, episode: 4 }]
  assert.equal(nextSavedEpisode(items, items[0]), undefined)
  assert.equal(nextSavedEpisode(items, { mediaId: 3, episode: 3 }), items[2])
})
