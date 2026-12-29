import { test } from 'node:test'
import assert from 'node:assert/strict'
import { toggleTitle, createCollection } from './collections.ts'

test('collection names are trimmed and unique, and titles toggle independently', () => {
  const lists = createCollection([], '  Weekend  ')
  assert.equal(lists[0].name, 'Weekend')
  assert.equal(createCollection(lists, 'weekend').length, 1)
  assert.equal(createCollection(lists, ' ').length, 1)
  const title = { id: 3, title: 'Example' }
  const saved = toggleTitle(lists, 'Weekend', title)
  assert.deepEqual(saved[0].items, [title])
  assert.deepEqual(toggleTitle(saved, 'Weekend', title)[0].items, [])
  assert.equal(lists[0].items.length, 0)
})
