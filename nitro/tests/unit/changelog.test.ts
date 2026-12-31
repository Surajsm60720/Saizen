import { expect, test } from 'bun:test'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { APP_VERSION, CHANGELOG } from '../../src/lib/version'

test('changelog preserves all entries and current version', () => {
  expect(APP_VERSION).toBe('1.6.0')
  expect(CHANGELOG.length).toBe(25)
  expect(CHANGELOG[0]?.version).toBe('1.6.0')
  expect(CHANGELOG[0]?.title).toBe('Saizen goes native')
  expect(CHANGELOG[CHANGELOG.length - 1]?.version).toBe('1.0')
})

test('generated changelog copies stay in sync with packages/shared/changelog.json', () => {
  const repoRoot = resolve(import.meta.dir, '../../..')
  const sharedPath = resolve(repoRoot, 'packages/shared/changelog.json')
  if (!existsSync(sharedPath)) return

  const source = JSON.parse(readFileSync(sharedPath, 'utf8'))
  const shared = Array.isArray(source.shared) ? source.shared : []

  const checks = [
    {
      path: resolve(repoRoot, 'nitro/src/lib/changelog.generated.json'),
      expected: [...(source.ios ?? []), ...shared],
    },
    {
      path: resolve(repoRoot, 'apps/web/src/lib/changelog.generated.json'),
      expected: [...(source.web ?? []), ...shared],
    },
    {
      path: resolve(repoRoot, 'apps/macos/Resources/Changelog.json'),
      expected: source.mac ?? [],
    },
  ]

  for (const check of checks) {
    const actual = readFileSync(check.path, 'utf8')
    const expected = JSON.stringify(check.expected, null, 2) + '\n'
    expect(actual).toBe(expected)
  }
})
