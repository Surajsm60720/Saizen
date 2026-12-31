#!/usr/bin/env node
import { readFileSync, writeFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const sourcePath = resolve(root, 'packages/shared/changelog.json')
const source = JSON.parse(readFileSync(sourcePath, 'utf8'))

const shared = Array.isArray(source.shared) ? source.shared : []
const targets = [
  {
    path: resolve(root, 'apps/macos/Resources/Changelog.json'),
    data: source.mac ?? [],
  },
  {
    path: resolve(root, 'nitro/src/lib/changelog.generated.json'),
    data: [...(source.ios ?? []), ...shared],
  },
  {
    path: resolve(root, 'apps/web/src/lib/changelog.generated.json'),
    data: [...(source.web ?? []), ...shared],
  },
]

const checkOnly = process.argv.includes('--check')
let stale = []

for (const target of targets) {
  const expected = JSON.stringify(target.data, null, 2) + '\n'
  if (checkOnly) {
    let actual = ''
    try {
      actual = readFileSync(target.path, 'utf8')
    } catch {
      actual = ''
    }
    if (actual !== expected) stale.push(target.path)
  } else {
    writeFileSync(target.path, expected, 'utf8')
  }
}

if (checkOnly) {
  if (stale.length > 0) {
    console.error('Out-of-date generated changelog files:\n' + stale.join('\n'))
    console.error('Run: node scripts/sync-changelog.mjs')
    process.exit(1)
  }
  console.log('All generated changelog copies are up to date.')
} else {
  console.log(`Synced ${targets.length} changelog targets from packages/shared/changelog.json.`)
}
