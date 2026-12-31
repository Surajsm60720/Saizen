import { cleanup, describe, expect, it, render, waitFor } from 'nitro-ui-harness'
import { Text } from '../../src/ui/Text'
import { ThemeProvider } from '../../src/ui/theme'
import { useProfile } from '../../src/lib/app/useProfile'

type Snapshot = ReturnType<typeof useProfile<string>>
let latest: Snapshot

function Probe({ id, fetcher }: { id: number; fetcher: (id: number) => Promise<string | null> }) {
  latest = useProfile(id, fetcher)
  return <ThemeProvider><Text>{latest.data ?? 'none'}</Text></ThemeProvider>
}

describe('useProfile', () => {
  it('recovers from a failure on retry', async () => {
    let calls = 0
    const fetcher = async () => {
      calls += 1
      if (calls === 1) throw new Error('offline')
      return 'Frieren'
    }
    await render(<Probe id={1} fetcher={fetcher} />)
    await waitFor(() => { expect(latest.failed).toBe(true) })
    latest.retry()
    await waitFor(() => { expect(latest.data).toBe('Frieren') })
    expect(latest.failed).toBe(false)
    expect(calls).toBe(2)
    await cleanup()
  })

  it('ignores a slow result for the previous person', async () => {
    const pending = new Map<number, (value: string) => void>()
    const fetcher = (id: number) => new Promise<string>((resolve) => { pending.set(id, resolve) })
    const view = await render(<Probe id={1} fetcher={fetcher} />)
    await waitFor(() => { expect(pending.has(1)).toBe(true) })
    await view.rerender(<Probe id={2} fetcher={fetcher} />)
    await waitFor(() => { expect(pending.has(2)).toBe(true) })
    pending.get(2)!('Fern')
    await waitFor(() => { expect(latest.data).toBe('Fern') })
    pending.get(1)!('Frieren')
    await new Promise((resolve) => setTimeout(resolve, 50))
    expect(latest.data).toBe('Fern')
    await cleanup()
  })
})
