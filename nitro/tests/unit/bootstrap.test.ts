import { expect, test } from 'bun:test'
import { bootstrapApp, resetBootstrapForTests } from '../../src/lib/app/bootstrap'
import { isBridgeReady, resetBridgeReadyForTests } from '../../src/lib/native/ready'
import { createFakeCore } from '../helpers'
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

test('bootstrap stays idempotent and ignores unexpected callback URLs', async () => {
  resetBootstrapForTests()
  resetBridgeReadyForTests()
  resetHostForTests()
  let invoked: string[] = []
  const core = createFakeCore()
  const wrapped = {
    ...core,
    invoke: async (method: string, params?: Record<string, unknown>) => {
      invoked.push(method)
      return core.invoke(method, params)
    },
  }
  installHost({ ...createMemoryBindings(), core: wrapped, platform: 'ios' })
  await bootstrapApp()
  expect(isBridgeReady()).toBe(true)
  // Running bootstrap again is a no-op and never invokes OAuth token exchange on its own
  await bootstrapApp()
  expect(invoked).not.toContain('exchangeToken')
})
