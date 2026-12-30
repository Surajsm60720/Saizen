import { expect, test } from 'bun:test'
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
