import { test } from 'node:test'
import assert from 'node:assert/strict'
import { resumePosition, chooseSource } from './playback.ts'

test('resume only an unfinished episode with a valid position', () => {
  const progress = { positionSec: 243, durationSec: 1440, completed: false }
  assert.equal(resumePosition(progress), 243)
  assert.equal(resumePosition({ ...progress, completed: true }), 0)
  assert.equal(resumePosition({ ...progress, positionSec: 1441 }), 0)
  assert.equal(resumePosition(null), 0)
})

test('retry skips failed providers and stops when none are left', () => {
  const candidates = [{ moduleId: 'first' }, { moduleId: 'other' }]
  const failed = new Set(['first'])
  assert.equal(chooseSource(candidates, failed)?.moduleId, 'other')
  failed.add('other')
  assert.equal(chooseSource(candidates, failed), undefined)
})

test('low data prefers a smaller fixed stream and can retry a lower quality from the same provider', () => {
  const candidates = [
    { moduleId: 'a', kind: 'mp4', quality: '1080p' },
    { moduleId: 'a', kind: 'mp4', quality: '480p' },
    { moduleId: 'b', kind: 'mp4', quality: '720p' }
  ]
  assert.equal(chooseSource(candidates, new Set(), true)?.quality, '480p')
  assert.equal(chooseSource(candidates, new Set(['a:1080p']), true)?.quality, '480p')
})
