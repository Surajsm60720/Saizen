import { saizenFetch, saizenFetchJson } from '@/lib/extensions/fetch'

const malToAni = new Map<number, number | null>()
const aniToMal = new Map<number, number | null>()

/** Matches found before, so a refresh only looks up titles that are new to the list. */
const SAVED_KEY = 'saizen:mal-anilist-ids'
let loaded = false

function loadSaved() {
  if (loaded || typeof window === 'undefined') return
  loaded = true
  try {
    for (const [mal, ani] of JSON.parse(localStorage.getItem(SAVED_KEY) || '[]') as Array<[number, number]>) {
      if (!malToAni.has(mal)) malToAni.set(mal, ani)
      if (!aniToMal.has(ani)) aniToMal.set(ani, mal)
    }
  } catch {
    /* start empty */
  }
}

function save() {
  try {
    const known = [...malToAni].filter((pair) => pair[1])
    localStorage.setItem(SAVED_KEY, JSON.stringify(known.slice(-5000)))
  } catch {
    /* quota */
  }
}

type ArmIds = {
  anilist?: number | null
  myanimelist?: number | null
}

async function armLookup(
  source: 'anilist' | 'myanimelist',
  id: number
): Promise<ArmIds | null> {
  try {
    return await saizenFetchJson<ArmIds>(
      `https://arm.haglund.dev/api/v2/ids?source=${source}&id=${id}&include=anilist,myanimelist`
    )
  } catch {
    return null
  }
}

/** Resolve MAL → AniList id (null if unknown). */
export async function malToAnilistId(malId: number): Promise<number | null> {
  if (!malId) return null
  loadSaved()
  if (malToAni.has(malId)) return malToAni.get(malId) ?? null
  const arm = await armLookup('myanimelist', malId)
  const ani = arm?.anilist && arm.anilist > 0 ? arm.anilist : null
  malToAni.set(malId, ani)
  if (ani) aniToMal.set(ani, malId)
  return ani
}

/** Resolve AniList → MAL id (null if unknown). */
export async function anilistToMalId(anilistId: number): Promise<number | null> {
  if (!anilistId) return null
  if (aniToMal.has(anilistId)) return aniToMal.get(anilistId) ?? null
  const arm = await armLookup('anilist', anilistId)
  const mal = arm?.myanimelist && arm.myanimelist > 0 ? arm.myanimelist : null
  aniToMal.set(anilistId, mal)
  if (mal) malToAni.set(mal, anilistId)
  return mal
}

/**
 * Canonical app media id: prefer AniList when ARM knows it, else MAL id.
 * Downstream stream mapping already uses idMal / title when needed.
 */
export async function canonicalMediaId(malId: number, knownAni?: number | null): Promise<number> {
  if (knownAni && knownAni > 0) {
    aniToMal.set(knownAni, malId)
    malToAni.set(malId, knownAni)
    return knownAni
  }
  const ani = await malToAnilistId(malId)
  return ani ?? malId
}

export async function mapMalIdsToCanonical(
  malIds: number[]
): Promise<Map<number, number>> {
  loadSaved()
  const unique = [...new Set(malIds.filter((id) => id > 0))]
  const missing = unique.filter((id) => !malToAni.has(id))
  const chunks: number[][] = []
  for (let i = 0; i < missing.length; i += 100) chunks.push(missing.slice(i, i + 100))
  // One request per 100 titles. Asking for them one at a time took minutes on a long list.
  const results = await Promise.all(chunks.map((ids) => armLookupMany(ids).catch(() => null)))
  results.forEach((rows, index) => {
    if (!rows) return
    chunks[index]!.forEach((mal, at) => {
      const row = rows[at]
      const ani = row?.myanimelist === mal && row.anilist && row.anilist > 0 ? row.anilist : null
      malToAni.set(mal, ani)
      if (ani) aniToMal.set(ani, mal)
    })
  })
  if (missing.length) save()
  return new Map(unique.map((mal) => [mal, malToAni.get(mal) ?? mal]))
}

/** Up to 100 MAL ids at once. The answer keeps the order of the question. */
async function armLookupMany(malIds: number[]): Promise<Array<ArmIds | null>> {
  const res = await saizenFetch('https://arm.haglund.dev/api/v2/ids?include=anilist,myanimelist', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
    body: JSON.stringify(malIds.map((myanimelist) => ({ myanimelist })))
  })
  if (!res.ok) throw new Error(`HTTP ${res.status}`)
  return (await res.json()) as Array<ArmIds | null>
}
