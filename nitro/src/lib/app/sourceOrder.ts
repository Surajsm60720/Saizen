import type { StreamCandidate } from '@saizen/shared'

/** Identity of a stream row. Repeats of the same key get a running number. */
export function candidateKeys(candidates: StreamCandidate[]): string[] {
  const seen = new Map<string, number>()
  return candidates.map((candidate) => {
    const base = [candidate.moduleId, candidate.quality ?? '', candidate.kind, candidate.title ?? ''].join('|')
    const count = seen.get(base) ?? 0
    seen.set(base, count + 1)
    return count ? `${base}#${count}` : base
  })
}

/**
 * Keeps rows where they were first shown while new sources arrive.
 * Rows still present keep their place, new rows go to the end, and rows the
 * search dropped are removed.
 */
export function stableOrder(previous: string[], candidates: StreamCandidate[]): {
  order: string[]
  rows: Array<{ key: string; candidate: StreamCandidate }>
} {
  const keys = candidateKeys(candidates)
  const byKey = new Map(keys.map((key, index) => [key, candidates[index]!]))
  const order = previous.filter((key) => byKey.has(key))
  const kept = new Set(order)
  for (const key of keys) if (!kept.has(key)) order.push(key)
  return { order, rows: order.map((key) => ({ key, candidate: byKey.get(key)! })) }
}
