import type {
  AniCharacter,
  AniStaff,
  AnimeCharacterEdge,
  AnimeFuzzyDate,
  AnimeRelationNode,
  AnimeStaffEdge
} from '@/lib/anilist'

export type Fact = { label: string; value: string }
export type Biography = { text: string; facts: Fact[]; hasSpoilers: boolean }

export type PersonLink = {
  id: number
  name: string
  role?: string
  image?: string | null
}

export type Credit = { media: AnimeRelationNode; roles: string[] }

const MONTHS = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
]
const ENTITIES: Record<string, string> = {
  amp: '&', quot: '"', apos: "'", lt: '<', gt: '>', nbsp: ' ', mdash: '—', ndash: '–', hellip: '…', rsquo: '’', lsquo: '‘'
}

/** AniList and MAL both serve a stock picture when nobody has uploaded one. */
export function portrait(url?: string | null): string | null {
  return url && !/\/default\.(?:jpe?g|png)|questionmark/i.test(url) ? url : null
}

export function roleLabel(role?: string | null): string | undefined {
  const text = role?.trim()
  if (!text) return undefined
  // AniList enum values are upper case. Crew credits are already written out.
  return /^[A-Z_]+$/.test(text) && text.length > 3
    ? text.replaceAll('_', ' ').toLowerCase().replace(/\b\w/g, (c) => c.toUpperCase())
    : text
}

/** Shows the known parts of a date and never fills in the missing ones. */
export function formatPartialDate(date?: AnimeFuzzyDate | null): string | null {
  const month = date?.month ? MONTHS[date.month - 1] : undefined
  const day = month && date?.day && date.day <= 31 ? date.day : undefined
  const year = date?.year || undefined
  if (month && day) return year ? `${month} ${day}, ${year}` : `${month} ${day}`
  if (month) return year ? `${month} ${year}` : month
  return year ? String(year) : null
}

function decodeEntities(text: string): string {
  return text.replace(/&(#x[\da-f]+|#\d+|\w+);/gi, (match, code: string) => {
    if (code[0] !== '#') return ENTITIES[code.toLowerCase()] ?? match
    const point = /^#x/i.test(code) ? parseInt(code.slice(2), 16) : Number(code.slice(1))
    return point > 0 && point <= 0x10ffff ? String.fromCodePoint(point) : match
  })
}

function plain(text: string): string {
  return text
    .replace(/(__|\*\*)(.+?)\1/g, '$2')
    .replace(/(?<![\w*])([_*])(?=\S)([^\n]*?\S)\1(?![\w*])/g, '$2')
}

const HIDDEN = '[spoiler]'
const OPEN = '\u0001'
const CLOSE = '\u0002'
const LINK = /\[([^\]\n]*)\]\(\s*(?:https?:\/\/|\/)[^\s)]*\s*\)/g

/**
 * Turns AniList markdown, HTML or MAL plain text into readable text. Leading
 * `__Label:__ value` lines become facts. Spoilers stay out until revealed.
 */
export function parseBiography(raw: string | null | undefined, reveal = false): Biography {
  const source = decodeEntities(
    (raw ?? '')
      .replace(/\r/g, '')
      .replace(/<span class=['"]markdown_spoiler['"]><span>([\s\S]*?)<\/span><\/span>/gi, '~!$1!~')
      .replace(/<br\s*\/?>\n?/gi, '\n')
      .replace(/<\/p>\s*/gi, '\n\n')
      .replace(/<li>/gi, '- ')
      .replace(/<\/?[a-z][^>]*>/gi, '')
  )
    .replace(/\b(?:img\d*%?|youtube|webm)\([^)]*\)/gi, '')
    .replace(/~~~/g, '')
    .replace(/^[ \t]*(?:#{1,6}[ \t]+|>[ \t]?)/gm, '')
    .replace(/^[ \t]*([-*_])(?:[ \t]*\1){2,}[ \t]*$/gm, '')
    .replace(LINK, (link) => link.replace(/\s*\n\s*/g, ''))

  let hasSpoilers = false
  // Give every line of a spoiler its own markers so lines can be read one at a time.
  const hide = (body: string) => {
    const text = body.replaceAll(OPEN, '').replaceAll(CLOSE, '')
    if (!text.trim()) return ''
    hasSpoilers = true
    return text.split('\n').map((line) => (line.trim() ? OPEN + line.trim() + CLOSE : '')).join('\n')
  }
  const lines = source
    .replace(/~!((?:(?!~!)[\s\S])*?)!~/g, (_, body: string) => hide(body))
    // Hide the rest after an opening marker nobody closed. "Nya~!" is speech, not a marker.
    .replace(/(?<![\p{L}\p{N}])~!(?=[\p{L}\p{N}_*[])([\s\S]*)$/u, (_, body: string) => hide(body))
    .split('\n')

  const facts: Fact[] = []
  const kept: string[] = []
  for (const line of lines) {
    // A row of profile links has nothing to read once the links are gone.
    if (line.match(LINK) && !line.replace(LINK, '').replace(/[\s|·•,/-]/g, '')) continue
    const visible = reveal
      ? line.replaceAll(OPEN, '').replaceAll(CLOSE, '')
      : /^\s*\u0001[^\u0002]*\u0002\s*$/.test(line) ? null : line.replace(/\u0001[^\u0002]*\u0002/g, HIDDEN)
    if (visible === null) continue
    const text = visible.replace(LINK, '$1').trim()
    const fact = /^(__|\*\*)([^:\n]{1,40}?)(?::\1|\1\s*:)\s*(.+)$/.exec(text)
    if (fact) {
      const value = plain(fact[3]!).trim()
      if (value !== HIDDEN) facts.push({ label: plain(fact[2]!).trim(), value })
    } else {
      kept.push(plain(text).replace(/^[-*]\s+/, '• ').replace(/[ \t]{2,}/g, ' '))
    }
  }
  return { text: kept.join('\n').replace(/\n{3,}/g, '\n\n').trim(), facts, hasSpoilers }
}

/** Joins fact lists, dropping empty values and repeated labels. */
export function mergeFacts(...groups: Array<Array<{ label: string; value?: string | null }>>): Fact[] {
  const seen = new Set<string>()
  return groups.flat().flatMap(({ label, value }) => {
    const key = label.toLowerCase()
    if (!value?.trim() || seen.has(key)) return []
    seen.add(key)
    return [{ label, value: value.trim() }]
  })
}

type NamedPerson = AniCharacter | AniStaff

export function personName(person: Pick<NamedPerson, 'name'>): string {
  return person.name?.full?.trim() || person.name?.native?.trim() || 'Unknown name'
}

export function nativeName(person: Pick<NamedPerson, 'name'>): string | null {
  const native = person.name?.native?.trim()
  return native && native !== personName(person) ? native : null
}

const aliases = (person: NamedPerson) =>
  (person.name?.alternative ?? []).map((name) => name?.trim()).filter(Boolean).slice(0, 5).join(', ')
const favourites = (person: NamedPerson) =>
  person.favourites ? String(person.favourites).replace(/\B(?=(\d{3})+$)/g, ',') : null

export function characterFacts(person: AniCharacter): Array<{ label: string; value?: string | null }> {
  return [
    { label: 'Gender', value: person.gender },
    // AniList writes an open-ended age as "15-".
    { label: 'Age', value: person.age?.replace(/(\d)-(?=$|[\s,])/g, '$1+') },
    { label: 'Born', value: formatPartialDate(person.dateOfBirth) },
    { label: 'Also called', value: aliases(person) },
    { label: 'Favourites', value: favourites(person) }
  ]
}

export function staffFacts(person: AniStaff): Array<{ label: string; value?: string | null }> {
  const [start, end] = person.yearsActive ?? []
  return [
    { label: 'Occupation', value: person.primaryOccupations?.slice(0, 3).join(', ') },
    { label: 'From', value: person.homeTown },
    { label: 'Born', value: formatPartialDate(person.dateOfBirth) },
    { label: 'Active', value: start ? (end ? `${start}–${end}` : `Since ${start}`) : null },
    { label: 'Also called', value: aliases(person) },
    { label: 'Favourites', value: favourites(person) }
  ]
}

/** One entry per person, with every role they hold on the title. */
function groupPeople(people: PersonLink[]): PersonLink[] {
  const byId = new Map<number, { person: PersonLink; roles: string[] }>()
  for (const person of people) {
    const entry = byId.get(person.id) ?? { person, roles: [] }
    if (person.role && !entry.roles.includes(person.role)) entry.roles.push(person.role)
    byId.set(person.id, entry)
  }
  return [...byId.values()].map(({ person, roles }) => ({ ...person, role: roles.join(', ') || undefined }))
}

type Node = { id: number; name?: { full?: string | null } | null; image?: { large?: string | null } | null }

function link(node: Node | null | undefined, role?: string | null): PersonLink[] {
  if (!node?.id) return []
  return [{ id: node.id, name: node.name?.full?.trim() || 'Unknown name', role: role ?? undefined, image: portrait(node.image?.large) }]
}

export function castOf(edges?: AnimeCharacterEdge[] | null): PersonLink[] {
  return groupPeople((edges ?? []).flatMap((edge) => link(edge?.node, roleLabel(edge?.role))))
}

/** Voice actors with their own ids. The role is the character they play. */
export function voiceActorsOf(edges?: AnimeCharacterEdge[] | null): PersonLink[] {
  return groupPeople((edges ?? []).flatMap((edge) =>
    (edge?.voiceActors ?? []).flatMap((actor) => actor?.name?.full ? link(actor, edge.node?.name?.full) : [])))
}

export function crewOf(edges?: AnimeStaffEdge[] | null): PersonLink[] {
  return groupPeople((edges ?? []).flatMap((edge) => link(edge?.node, roleLabel(edge?.role))))
}

function first<T>(items: T[], matches: (item: T) => boolean): T[] {
  return [...items.filter(matches), ...items.filter((item) => !matches(item))]
}

/** One card per title. Adult titles stay in the adult area. */
export function groupCredits(
  rows: Array<{ media?: AnimeRelationNode | null; role?: string | null }>,
  from?: number
): Credit[] {
  const byId = new Map<number, Credit>()
  for (const { media, role } of rows) {
    if (!media?.id || media.isAdult) continue
    const credit = byId.get(media.id) ?? { media, roles: [] }
    const label = roleLabel(role)
    if (label && !credit.roles.includes(label)) credit.roles.push(label)
    byId.set(media.id, credit)
  }
  return first([...byId.values()], (credit) => credit.media.id === from)
}

export function characterCredits(person: AniCharacter, from?: number): Credit[] {
  return groupCredits((person.media?.edges ?? []).map((edge) => ({ media: edge.node, role: edge.characterRole })), from)
}

/** Actors for the title the viewer came from are listed first. */
export function characterVoices(person: AniCharacter, from?: number): PersonLink[] {
  const edges = (person.media?.edges ?? []).filter((edge) => !edge.node?.isAdult)
  return groupPeople(first(edges, (edge) => edge.node?.id === from)
    .flatMap((edge) => (edge.voiceActors ?? []).flatMap((actor) => link(actor))))
}

export function staffCredits(person: AniStaff, from?: number): Credit[] {
  return groupCredits((person.staffMedia?.edges ?? []).map((edge) => ({ media: edge.node, role: edge.staffRole })), from)
}

/** Characters this person voices. The role is a title they appear in. */
export function voiceRoles(person: AniStaff, titleOf: (media: AnimeRelationNode) => string, from?: number): PersonLink[] {
  const seen = new Set<number>()
  const roles = (person.characters?.edges ?? []).flatMap((edge) => {
    const all = edge?.media ?? []
    const media = all.filter((item) => item && !item.isAdult)
    if (!edge?.node?.id || seen.has(edge.node.id) || (all.length > 0 && media.length === 0)) return []
    seen.add(edge.node.id)
    const origin = media.find((item) => item.id === from)
    const shown = origin ?? media[0]
    return link(edge.node, shown ? titleOf(shown) : undefined).map((person) => ({ person, origin: Boolean(origin) }))
  })
  return first(roles, (role) => role.origin).map((role) => role.person)
}
