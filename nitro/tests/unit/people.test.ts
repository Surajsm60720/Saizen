import { afterEach, describe, expect, spyOn, test } from 'bun:test'
import {
  characterFacts, characterVoices, crewOf, formatPartialDate, groupCredits, mergeFacts, parseBiography, portrait,
  staffFacts, voiceActorsOf, voiceRoles,
} from '@/lib/app/people'
import { mapJikanCharacterDetail, mapJikanCharacters, mapJikanPersonDetail } from '@/lib/catalog/jikanMap'
import * as client from '@/lib/anilist/client'
import * as jikan from '@/lib/catalog/jikanCatalog'
import { fetchCharacter, fetchStaff } from '@/lib/catalog/routed'

const luffy = `__Devil Fruit:__ Gomu Gomu no Mi
~!__True Devil Fruit:__ Hito Hito no Mi
__True Devil Fruit Type:__ Mythical Zoan!~
__Bounty:__ ~!3,000,000,000!~

Captain of the _Straw Hats_. He meets [Shanks](https://anilist.co/character/727), ~!his hero!~, early.`

describe('biography', () => {
  test('keeps every spoiler out until it is revealed', () => {
    const bio = parseBiography(luffy)
    expect(bio.hasSpoilers).toBe(true)
    expect(bio.facts).toEqual([{ label: 'Devil Fruit', value: 'Gomu Gomu no Mi' }])
    expect(bio.text).toBe('Captain of the Straw Hats. He meets Shanks, [spoiler], early.')
    const shown = parseBiography(luffy, true)
    expect(shown.facts.map((fact) => fact.label)).toEqual(['Devil Fruit', 'True Devil Fruit', 'True Devil Fruit Type', 'Bounty'])
    expect(shown.text).toContain('Shanks, his hero, early.')
  })
  test('hides an unclosed spoiler and AniList HTML spoilers', () => {
    expect(parseBiography('Safe\n~!Secret').text).toBe('Safe')
    const html = "<p>One<br />\nTwo &amp; three <span class='markdown_spoiler'><span>Secret</span></span></p>\n<p>Next</p>"
    expect(parseBiography(html).text).toBe('One\nTwo & three [spoiler]\n\nNext')
  })
  test('a tilde in speech is not a spoiler', () => {
    const bio = parseBiography('She says "Nya~!" when happy. Yay~!! She loves fish.\n\nTwo sisters. ~!One is evil!~')
    expect(bio.text).toBe('She says "Nya~!" when happy. Yay~!! She loves fish.\n\nTwo sisters. [spoiler]')
  })
  test('reads links with stray whitespace and drops leftover markup', () => {
    expect(parseBiography('[Site](https://a.b) | [YouTube]( https://www.youtube.com/@hanazawa_kana/)\nText').text).toBe('Text')
    expect(parseBiography('[Profile (Racoon Dog)](https://www.raccoon-dog.co.jp/x\n)\n\nText').text).toBe('Text')
    expect(parseBiography('# Early life\n> Quote\n***\n~~~Centered~~~').text).toBe('Early life\nQuote\n\nCentered')
  })
  test('drops link-only rows and leaves headings and lists readable', () => {
    const bio = parseBiography('__Height:__ 157 cm\n\n[Twitter](https://x.com/a) | [Profile (Haikyo)](https://h.jp/p?ID=1)\n\nAn actor.\n\n**Other roles:**\n- Gretel - Mary Skelter')
    expect(bio.facts).toEqual([{ label: 'Height', value: '157 cm' }])
    expect(bio.text).toBe('An actor.\n\nOther roles:\n• Gretel - Mary Skelter')
  })
  test('does not eat ordinary underscores, asterisks or angle brackets', () => {
    expect(parseBiography('snake_case_name and 2 * 3 * 4, x < y').text).toBe('snake_case_name and 2 * 3 * 4, x < y')
    expect(parseBiography(null)).toEqual({ text: '', facts: [], hasSpoilers: false })
  })
})

describe('facts', () => {
  test('dates show only what is known', () => {
    expect(formatPartialDate({ year: 1990, month: 9, day: 27 })).toBe('September 27, 1990')
    expect(formatPartialDate({ year: null, month: 5, day: 5 })).toBe('May 5')
    expect(formatPartialDate({ year: 1990, month: 9, day: null })).toBe('September 1990')
    expect(formatPartialDate({ year: 1990, month: null, day: 4 })).toBe('1990')
    expect(formatPartialDate({ year: null, month: null, day: 4 })).toBeNull()
    expect(formatPartialDate({ year: null, month: 13, day: 4 })).toBeNull()
  })
  test('omits empty values and repeated labels', () => {
    const facts = mergeFacts(characterFacts({ id: 1, age: '12-17 (Naruto), 27- (Boruto)', favourites: 1234567 }), [{ label: 'age', value: '99' }])
    expect(facts).toEqual([{ label: 'Age', value: '12-17 (Naruto), 27+ (Boruto)' }, { label: 'Favourites', value: '1,234,567' }])
    expect(mergeFacts(staffFacts({ id: 1, yearsActive: [2008] }))).toEqual([{ label: 'Active', value: 'Since 2008' }])
  })
  test('treats stock portraits as missing', () => {
    expect(portrait('https://s4.anilist.co/file/anilistcdn/staff/large/default.jpg')).toBeNull()
    expect(portrait('https://s4.anilist.co/file/anilistcdn/staff/large/n112215.png')).not.toBeNull()
  })
})

describe('people and credits', () => {
  const actor = { id: 112215, name: { full: 'Atsumi Tanezaki' } }
  test('voice actors keep their own id and list each character', () => {
    expect(voiceActorsOf([
      { role: 'MAIN', node: { id: 1, name: { full: 'Frieren' } }, voiceActors: [actor] },
      { role: 'SUPPORTING', node: { id: 2, name: { full: 'Mimic' } }, voiceActors: [actor, null] },
    ])).toEqual([{ id: 112215, name: 'Atsumi Tanezaki', role: 'Frieren, Mimic', image: null }])
  })
  test('crew roles merge and enum roles are readable', () => {
    expect(crewOf([
      { role: 'Director ', node: { id: 5, name: { full: 'A' } } },
      { role: 'Storyboard (ep 7)', node: { id: 5, name: { full: 'A' } } },
      { role: 'Director', node: null },
    ]).map((person) => person.role)).toEqual(['Director, Storyboard (ep 7)'])
  })
  test('credits merge roles, skip adult titles and lead with the originating title', () => {
    const credits = groupCredits([
      { media: { id: 1 }, role: 'Director' }, { media: { id: 2, isAdult: true }, role: 'Director' },
      { media: { id: 3 }, role: 'MAIN' }, { media: { id: 3 }, role: 'Storyboard' }, { media: null },
    ], 3)
    expect(credits.map((credit) => [credit.media.id, credit.roles])).toEqual([[3, ['Main', 'Storyboard']], [1, ['Director']]])
  })
  test('the originating title decides which voice actor and title come first', () => {
    const person = { id: 1, media: { edges: [
      { node: { id: 10 }, voiceActors: [{ id: 7, name: { full: 'Film' } }] },
      { node: { id: 20 }, voiceActors: [{ id: 8, name: { full: 'Series' } }] },
    ] } }
    expect(characterVoices(person, 20).map((voice) => voice.id)).toEqual([8, 7])
    const staff = { id: 1, characters: { edges: [
      { node: { id: 4 }, media: [{ id: 10 }] }, { node: { id: 5 }, media: [{ id: 10 }, { id: 20 }] },
      { node: { id: 6 }, media: [{ id: 30, isAdult: true }] },
    ] } }
    expect(voiceRoles(staff, (media) => `T${media.id}`, 20).map((role) => [role.id, role.role])).toEqual([[5, 'T20'], [4, 'T10']])
  })
})

describe('catalog identity', () => {
  afterEach(() => {
    for (const spy of spies.splice(0)) spy.mockRestore()
  })
  const spies: Array<{ mockRestore: () => void }> = []

  test('MAL ids are never looked up on AniList, or the reverse', async () => {
    const aniCharacter = spyOn(client, 'fetchCharacter').mockResolvedValue({ id: 5 })
    const malCharacter = spyOn(jikan, 'jikanFetchCharacter').mockResolvedValue({ id: -5 })
    const aniStaff = spyOn(client, 'fetchStaff').mockRejectedValue(new Error('[Network] offline'))
    const malStaff = spyOn(jikan, 'jikanFetchStaff').mockResolvedValue({ id: -9 })
    spies.push(aniCharacter, malCharacter, aniStaff, malStaff)
    expect((await fetchCharacter(-5))?.id).toBe(-5)
    expect(malCharacter).toHaveBeenCalledWith(5)
    expect(aniCharacter).not.toHaveBeenCalled()
    await expect(fetchStaff(9)).rejects.toThrow('offline')
    expect(malStaff).not.toHaveBeenCalled()
  })
  test('fallback records carry MAL-only ids and voice actors', async () => {
    const voices = [
      { language: 'English', person: { mal_id: 3, name: 'Other, Person' } },
      { language: 'Japanese', person: { mal_id: 4, name: 'Tanezaki, Atsumi' } },
    ]
    const [edge] = await mapJikanCharacters([{ character: { mal_id: 2, name: 'Frieren' }, role: 'Main', voice_actors: voices }])
    expect(edge?.node?.id).toBe(-2)
    expect(edge?.voiceActors?.map((voice) => [voice?.id, voice?.name?.full])).toEqual([[-4, 'Atsumi Tanezaki']])
    const detail = mapJikanCharacterDetail({ mal_id: 2, name: 'Frieren', voices, anime: [{ role: 'Main', anime: { mal_id: 52991 } }] })
    expect(detail.media?.edges?.[0]?.node?.id).toBe(-52991)
    expect(characterVoices(detail).map((voice) => voice.id)).toEqual([-4])
    expect(mapJikanPersonDetail({ mal_id: 4, voices: [{ character: { mal_id: 2 } }] }).characters?.edges?.[0]?.node?.id).toBe(-2)
  })
  test('career paging loads extra pages for AniList ids and stops cleanly for MAL ids', async () => {
    const charPage = spyOn(client, 'fetchCharacterMediaPage').mockResolvedValue({
      edges: [{ characterRole: 'MAIN', node: { id: 101, type: 'ANIME' } }],
      hasNextPage: true,
    })
    const staffChars = spyOn(client, 'fetchStaffCharactersPage').mockResolvedValue({
      edges: [{ role: 'MAIN', node: { id: 201, name: { full: 'Fern' } } }],
      hasNextPage: false,
    })
    const staffMedia = spyOn(client, 'fetchStaffMediaPage').mockResolvedValue({
      edges: [{ staffRole: 'Director', node: { id: 301, type: 'ANIME' } }],
      hasNextPage: true,
    })
    spies.push(charPage, staffChars, staffMedia)

    const routed = await import('@/lib/catalog/routed')
    expect(await routed.fetchCharacterMediaPage(10, 2)).toEqual({
      edges: [{ characterRole: 'MAIN', node: { id: 101, type: 'ANIME' } }],
      hasNextPage: true,
    })
    expect(await routed.fetchStaffCharactersPage(20, 2)).toEqual({
      edges: [{ role: 'MAIN', node: { id: 201, name: { full: 'Fern' } } }],
      hasNextPage: false,
    })
    expect(await routed.fetchStaffMediaPage(20, 2)).toEqual({
      edges: [{ staffRole: 'Director', node: { id: 301, type: 'ANIME' } }],
      hasNextPage: true,
    })
    // Negative MAL ids do not page AniList
    expect(await routed.fetchCharacterMediaPage(-10, 2)).toEqual({ edges: [], hasNextPage: false })
    expect(await routed.fetchStaffCharactersPage(-20, 2)).toEqual({ edges: [], hasNextPage: false })
    expect(await routed.fetchStaffMediaPage(-20, 2)).toEqual({ edges: [], hasNextPage: false })
  })
  test('outage message explains why an AniList person cannot load from MAL', async () => {
    const { profileFailureMessage } = await import('@/lib/app/useProfile')
    const outageCopy = profileFailureMessage(176754, true)
    expect(outageCopy.title).toBe('AniList is unavailable')
    expect(outageCopy.message).toContain('MyAnimeList')
    const normalCopy = profileFailureMessage(176754, false)
    expect(normalCopy.title).toBe('Couldn’t load this page')
    const malCopy = profileFailureMessage(-4, true)
    expect(malCopy.title).toBe('Couldn’t load this page')
  })
})
