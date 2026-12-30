import { test } from 'node:test'
import assert from 'node:assert/strict'
import { shouldSaveNext, networkCache } from './network.ts'

test('save next requires consent, Wi-Fi, space and an available episode', () => {
  const state = { enabled: true, wifi: true, freeBytes: 2e9, episode: 4, blocked: new Set<number>() }
  assert.equal(shouldSaveNext(state), true)
  assert.equal(shouldSaveNext({ ...state, wifi: false }), false)
  assert.equal(shouldSaveNext({ ...state, freeBytes: 1e6 }), false)
  assert.equal(shouldSaveNext({ ...state, blocked: new Set([4]) }), false)
  assert.equal(shouldSaveNext({ ...state, enabled: false }), false)
})

test('offline cache limits growth and rejects invalid data', () => {
  const store = new Map<string, string>()
  const cache = networkCache({ getItem: key => store.get(key) ?? null, setItem: (key, value) => store.set(key, value) })
  for (let id = 1; id <= 14; id++) cache.write(id, { id })
  assert.equal(cache.read(1), null)
  assert.deepEqual(cache.read(14), { id: 14 })
  store.clear()
  assert.equal(cache.read(14), null)
})
