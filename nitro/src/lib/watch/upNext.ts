import type { AnimeRelationEdge } from '@/lib/anilist'

export function sequelChoices(edges: AnimeRelationEdge[]) {
  const choices = new Map<number, { id: number; title: string; cover?: string | null }>()
  for (const { node, relationType } of edges) {
    if (!node?.id || relationType !== 'SEQUEL' || node.type === 'MANGA') continue
    if (node.status === 'NOT_YET_RELEASED' || node.status === 'CANCELLED') continue
    const title = node.title?.userPreferred || node.title?.romaji || node.title?.english
    if (title) choices.set(node.id, { id: node.id, title, cover: node.coverImage?.large })
  }
  return [...choices.values()]
}

export function nextSavedEpisode<T extends { mediaId: number; episode: number }>(
  items: T[], current: { mediaId: number; episode: number }
) {
  return items.find(item => item.mediaId === current.mediaId && item.episode === current.episode + 1)
}
