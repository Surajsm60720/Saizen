/** Fired on window after the native bridge is installed (or the test host is ready). */
export const BRIDGE_READY_EVENT = 'saizen:bridge-ready'

let bridgeReady = false
const waiters: Array<() => void> = []

export function markBridgeReady() {
  bridgeReady = true
  if (typeof window !== 'undefined') {
    try {
      window.dispatchEvent(new Event(BRIDGE_READY_EVENT))
    } catch {
      /* host event target may reject DOM Event mutation */
    }
  }
  while (waiters.length) waiters.shift()?.()
}

export function isBridgeReady() {
  return bridgeReady
}

/** Resolves once native bridge install has finished. Does not time out. */
export function whenBridgeReady(): Promise<void> {
  if (bridgeReady) return Promise.resolve()
  return new Promise((resolve) => {
    if (bridgeReady) {
      resolve()
      return
    }
    waiters.push(resolve)
  })
}

export function resetBridgeReadyForTests() {
  bridgeReady = false
  waiters.length = 0
}
