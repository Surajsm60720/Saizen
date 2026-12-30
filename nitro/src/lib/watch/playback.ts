import type { StreamCandidate } from '@saizen/shared'
import type { WatchProgress } from './progress'

export function resumePosition(progress: Pick<WatchProgress, 'positionSec' | 'durationSec' | 'completed'> | null) {
  if (!progress || progress.completed) return 0
  const { positionSec, durationSec } = progress
  return Number.isFinite(positionSec) && positionSec > 0 && positionSec < durationSec ? positionSec : 0
}


type Source = Pick<StreamCandidate, 'moduleId' | 'kind' | 'quality'>

export function sourceKey(source: Source) {
  return `${source.moduleId}:${source.quality ?? ''}`
}

export function chooseSource<T extends Source>(candidates: T[], failed: Set<string>, lowData = false) {
  const eligible = candidates.filter(item => !failed.has(item.moduleId) && !failed.has(sourceKey(item)))
  if (!lowData) return eligible[0]
  const adaptive = eligible.find(item => item.kind === 'hls')
  if (adaptive) return adaptive
  return eligible.sort((a, b) =>
    (parseInt(a.quality ?? '') || Infinity) - (parseInt(b.quality ?? '') || Infinity)
  )[0]
}
