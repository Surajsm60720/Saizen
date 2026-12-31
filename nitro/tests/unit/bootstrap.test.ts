import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { bootstrapApp, resetBootstrapForTests } from '../../src/lib/app/bootstrap'
import { isBridgeReady, resetBridgeReadyForTests } from '../../src/lib/native/ready'
import { createFakeCore, installTestApp } from '../helpers'
import { resetHostForTests, installHost, createMemoryBindings } from '../../src/host/install'

test('bootstrap marks the bridge ready without waiting five seconds', async () => {
  resetBootstrapForTests()
  resetBridgeReadyForTests()
  resetHostForTests()
  installHost({ ...createMemoryBindings(), core: createFakeCore(), platform: 'ios' })
  const started = Date.now()
  await bootstrapApp()
  expect(isBridgeReady()).toBe(true)
  expect(Date.now() - started).toBeLessThan(1000)
})

test('cold-start OAuth callback URLs are stripped before NitroUI and ignored by JS', () => {
  const root = resolve(import.meta.dir, '../..')
  const appDelegate = readFileSync(resolve(root, 'ios/NitroUI/AppDelegate.swift'), 'utf8')
  expect(appDelegate).toContain('forwardedLaunchOptions?.removeValue(forKey: .url)')
  const sceneDelegate = readFileSync(resolve(root, 'ios/NitroUI/SceneDelegate.swift'), 'utf8')
  expect(sceneDelegate).toContain('URLContexts.filter { !SaizenCoreBridge.handleIncomingURL($0.url) }')
  const appTsx = readFileSync(resolve(root, 'src/App.tsx'), 'utf8')
  expect(appTsx).not.toContain('addEventListener(\'url\'')
  expect(appTsx).not.toContain('getInitialURL')
  expect(appTsx).not.toContain('linking=')
})
