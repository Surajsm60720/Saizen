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

test('bootstrap stays idempotent and ignores unexpected callback URL events', async () => {
  resetBootstrapForTests()
  resetBridgeReadyForTests()
  resetHostForTests()
  const prevWindow = (globalThis as { window?: unknown }).window
  const fakeWindow = new EventTarget()
  ;(globalThis as { window?: unknown }).window = fakeWindow
  try {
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

    // Send an unexpected OAuth callback URL event on the active window target and confirm JS ignores it.
    let dispatched = false
    fakeWindow.addEventListener('url', () => { dispatched = true })
    const urlEvent = Object.assign(new Event('url'), { url: 'saizen://auth/anilist?code=unexpected-test-code' })
    fakeWindow.dispatchEvent(urlEvent)
    fakeWindow.dispatchEvent(new Event('hashchange'))
    expect(dispatched).toBe(true)

    await bootstrapApp()
    expect(invoked).not.toContain('exchangeToken')
    expect(invoked).not.toContain('anilistExchange')
    expect(invoked).not.toContain('malExchange')
  } finally {
    resetBootstrapForTests()
    if (prevWindow === undefined) delete (globalThis as { window?: unknown }).window
    else (globalThis as { window?: unknown }).window = prevWindow
  }
})
