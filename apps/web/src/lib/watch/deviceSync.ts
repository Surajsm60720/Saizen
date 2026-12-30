import { Capacitor, registerPlugin } from '@capacitor/core'
import { isIncognitoMode } from '@/lib/privacy/incognito'
import { isAdultModeOn } from '@/lib/privacy/adult'
import { applySharedProgress, existingProgress, type WatchProgress } from './progress'
import { applySharedContinue, listContinueWatching } from './continue'

export type SharedPoint = Omit<WatchProgress, 'syncedEpisode'> & {
  title?: string
  cover?: string | null
  deleted?: boolean
}

const native = registerPlugin<{
  chooseSyncFolder(): Promise<{ connected: boolean }>
  disconnectSync(): Promise<void>
  syncHistory(data: { payload: string }): Promise<{ connected: boolean; payload?: string }>
}>('SaizenAuth')

const key = 'saizen:shared-progress'
const available = () => Capacitor.isNativePlatform() && !isIncognitoMode() && !isAdultModeOn()
let connected = false
let pending: Promise<void> | undefined
let timer: ReturnType<typeof setTimeout> | undefined
let revision = 0

function points(): Record<number, SharedPoint> {
  try {
    const raw = localStorage.getItem(key)
    if (raw) return JSON.parse(raw)
  } catch { return {} }
  // Bootstrap previous installations from the existing non-private Continue Watching rail.
  const prior = existingProgress()
  const entries: Record<number, SharedPoint> = {}
  for (const row of listContinueWatching()) {
    const point = prior.find(item => item.anilistId === row.anilistId && item.episode === row.episode)
    if (!point || point.completed || point.durationSec <= 0) continue
    const { anilistId, episode, idMal, positionSec, durationSec, completed, totalEpisodes, updatedAt } = point
    entries[anilistId] = { anilistId, episode, idMal, positionSec: Math.min(positionSec, durationSec),
      durationSec, completed, totalEpisodes, updatedAt, title: row.title, cover: row.cover }
  }
  return entries
}

export function recordSharedProgress(progress: WatchProgress) {
  if (!available() || progress.anilistId <= 0) return
  const entries = points()
  const { anilistId, episode, idMal, positionSec, durationSec, completed, totalEpisodes, updatedAt } = progress
  const row = listContinueWatching().find(item => item.anilistId === anilistId)
  const previous = entries[anilistId]
  if (previous?.completed && previous.episode === episode && completed && !previous.deleted) return
  entries[anilistId] = {
    anilistId, episode, idMal, completed, totalEpisodes, updatedAt,
    positionSec: Math.min(positionSec, durationSec), durationSec,
    title: row?.title ?? previous?.title, cover: row?.cover ?? previous?.cover
  }
  try { localStorage.setItem(key, JSON.stringify(entries)) } catch { return }
  if (completed && timer) { clearTimeout(timer); timer = undefined }
  if (connected && !timer) {
    timer = setTimeout(() => {
      timer = undefined
      void syncHistory().catch(() => {})
    }, completed ? 0 : 30_000)
  }
}

export function recordRemoval(anilistId: number) {
  if (!available()) return
  const entries = points()
  if (!entries[anilistId]) return
  entries[anilistId] = { ...entries[anilistId], deleted: true, updatedAt: Date.now() }
  try { localStorage.setItem(key, JSON.stringify(entries)) } catch { return }
  if (connected) void syncHistory().catch(() => {})
}

export async function chooseFolder() {
  if (!available()) return
  if ((await native.chooseSyncFolder()).connected) {
    localStorage.setItem('saizen:sync-connected', '1')
    await syncHistory()
  }
}

export async function disconnectFolder() {
  revision++
  clearTimeout(timer)
  timer = undefined
  await native.disconnectSync()
  connected = false
  localStorage.removeItem('saizen:sync-connected')
}

export function isFolderConnected() {
  return localStorage.getItem('saizen:sync-connected') === '1'
}

export async function syncHistory() {
  if (!available()) return
  while (pending) await pending
  if (!available()) return
  const current = revision
  const sync = async () => {
    const result = await native.syncHistory({ payload: JSON.stringify(Object.values(points())) })
    if (current !== revision || !available()) return
    connected = result.connected
    if (!connected || !result.payload) {
      localStorage.removeItem('saizen:sync-connected')
      return
    }
    localStorage.setItem('saizen:sync-connected', '1')
    const local = points()
    const incoming: SharedPoint[] = JSON.parse(result.payload)
    const changed = incoming.filter(item => (local[item.anilistId]?.updatedAt ?? 0) < item.updatedAt)
    if (!localStorage.getItem(key)) localStorage.setItem(key, JSON.stringify(local))
    if (!changed.length) return
    for (const item of changed) local[item.anilistId] = item
    applySharedProgress(changed)
    applySharedContinue(changed)
    localStorage.setItem(key, JSON.stringify(local))
  }
  pending = sync()
  try { await pending } finally { pending = undefined }
}
