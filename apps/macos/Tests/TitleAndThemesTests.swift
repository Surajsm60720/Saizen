import SwiftUI
import XCTest
@testable import Saizen

@MainActor
final class TitleAndThemesTests: XCTestCase {
    private func show(id: Int, title: String, year: Int, season: String) -> Anime {
        Anime(
            id: id, idMal: nil, isAdult: false,
            title: .init(english: title, romaji: title, native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: year, season: season,
            status: "FINISHED", averageScore: 85, episodes: 12,
            genres: ["Action"], synonyms: [], nextAiringEpisode: nil, description: nil
        )
    }

    func testFullFranchiseTraversalFollowsMultiHopInReleaseOrder() async {
        let s1 = show(id: 1, title: "Season 1", year: 2020, season: "SPRING")
        let s2 = show(id: 2, title: "Season 2", year: 2021, season: "FALL")
        let movie = show(id: 3, title: "Movie", year: 2021, season: "WINTER")
        let s3 = show(id: 4, title: "Season 3", year: 2023, season: "SUMMER")
        let manga = Anime(
            id: 5, idMal: nil, isAdult: false,
            title: .init(english: "Manga", romaji: "Manga", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "MANGA", seasonYear: 2018, season: nil,
            status: "RELEASING", averageScore: 90, episodes: nil,
            genres: [], synonyms: [], nextAiringEpisode: nil, description: nil
        )

        let graph: [Int: [TitleInfo.Relation]] = [
            2: [.init(relationType: "SEQUEL", node: s3), .init(relationType: "SIDE_STORY", node: movie)],
            3: [.init(relationType: "PARENT", node: s2)],
            4: [.init(relationType: "PREQUEL", node: s2)]
        ]

        let ordered = await TitleInfo.loadFranchise(
            root: s1,
            seedEdges: [
                .init(relationType: "SEQUEL", node: s2),
                .init(relationType: "ADAPTATION", node: manga)
            ],
            fetchRelations: { id in graph[id] ?? [] }
        )

        XCTAssertEqual(ordered.map(\.id), [1, 3, 2, 4])
    }

    func testFranchiseBatchesEachLevelReusesCacheAndStopsOn429() async throws {
        let s1 = show(id: 101, title: "S1", year: 2013, season: "SPRING")
        let s2 = show(id: 102, title: "S2", year: 2017, season: "SPRING")
        let ova = show(id: 103, title: "OVA", year: 2014, season: "FALL")
        let s3 = show(id: 104, title: "S3", year: 2018, season: "SUMMER")
        let s4 = show(id: 105, title: "S4", year: 2020, season: "WINTER")

        let graph: [Int: [TitleInfo.Relation]] = [
            102: [.init(relationType: "SEQUEL", node: s3)],
            103: [.init(relationType: "PARENT", node: s1)],
            104: [.init(relationType: "SEQUEL", node: s4)],
            105: [.init(relationType: "PREQUEL", node: s3)]
        ]

        var batches: [[Int]] = []
        let ordered = await TitleInfo.loadFranchise(
            root: s1,
            seedEdges: [.init(relationType: "SEQUEL", node: s2), .init(relationType: "SIDE_STORY", node: ova)],
            useCache: false,
            fetchBatch: { ids in
                batches.append(ids)
                return Dictionary(uniqueKeysWithValues: ids.map { ($0, graph[$0] ?? []) })
            }
        )
        // Level 1 ([102, 103]) in 1 batched request, Level 2 ([104]) in 1 batched request, Level 3 ([105]) in 1 batched request.
        XCTAssertEqual(batches, [[102, 103], [104], [105]])
        XCTAssertEqual(ordered.map(\.id), [101, 103, 102, 104, 105])

        // 429 on level 2 stops further requests while keeping what was already found
        var rateLimitedBatches: [[Int]] = []
        let partial = await TitleInfo.loadFranchise(
            root: s1,
            seedEdges: [.init(relationType: "SEQUEL", node: s2), .init(relationType: "SIDE_STORY", node: ova)],
            useCache: false,
            fetchBatch: { ids in
                rateLimitedBatches.append(ids)
                if rateLimitedBatches.count == 2 { throw Catalog.CatalogError.rateLimited }
                return Dictionary(uniqueKeysWithValues: ids.map { ($0, graph[$0] ?? []) })
            }
        )
        XCTAssertEqual(rateLimitedBatches.count, 2)
        XCTAssertEqual(partial.map(\.id), [101, 103, 102, 104])

        // Recent saved TitleDetailCache is reused without making network requests and preserves original savedAt
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        TitleInfo.clearFranchiseCache()
        let originalSavedAt = Date().addingTimeInterval(-3600)
        TitleDetailCache(info: nil, episodeInfo: nil, franchise: ordered, themes: nil, franchiseSavedAt: originalSavedAt).save(id: s1.id, dir: dir)
        let reused = await TitleInfo.loadFranchiseWithStatus(root: s1, seedEdges: [], cacheDir: dir, useCache: true)
        XCTAssertEqual(reused.items.map(\.id), ordered.map(\.id))
        XCTAssertTrue(reused.complete)
        XCTAssertEqual(try XCTUnwrap(reused.savedAt).timeIntervalSince1970, originalSavedAt.timeIntervalSince1970, accuracy: 1.0,
                       "Cache hit must preserve original savedAt so the 24h TTL does not slide forever")

        // Rate-limited partial load MUST NOT replace a fuller saved franchise
        let partialResult = await TitleInfo.loadFranchiseWithStatus(
            root: s1,
            seedEdges: [.init(relationType: "SEQUEL", node: s2)],
            useCache: false,
            fetchBatch: { _ in throw Catalog.CatalogError.rateLimited }
        )
        XCTAssertFalse(partialResult.complete)
        XCTAssertEqual(partialResult.items.count, 2)
        let merged = TitleInfo.mergeFranchise(existing: ordered, existingSavedAt: originalSavedAt, result: partialResult)
        XCTAssertEqual(merged.items.map(\.id), ordered.map(\.id), "Partial rate-limited result must not overwrite fuller saved franchise")
        XCTAssertEqual(merged.savedAt, originalSavedAt)
        TitleInfo.clearFranchiseCache()
    }

    func testTitleDetailCacheRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let s1 = show(id: 154587, title: "Frieren", year: 2023, season: "FALL")
        let cache = TitleDetailCache(
            info: nil,
            episodeInfo: EpisodeInfo(episodes: ["1": .init(title: ["en": "The Journey's End"], image: nil, overview: nil, runtime: 24)], episodeCount: 28),
            franchise: [s1],
            themes: ThemeNames.Themes(openings: ["OP1: Yuusha — YOASOBI"], endings: ["ED1: Anytime Anywhere — milet"])
        )
        cache.save(id: 154587, dir: dir)

        let loaded = TitleDetailCache.load(id: 154587, dir: dir)
        XCTAssertEqual(loaded?.episodeInfo?.episodeCount, 28)
        XCTAssertEqual(loaded?.episodeInfo?.episodes["1"]?.name, "The Journey's End")
        XCTAssertEqual(loaded?.franchise.map(\.id), [154587])
        XCTAssertEqual(loaded?.themes?.openings, ["OP1: Yuusha — YOASOBI"])
    }

    func testParseAnimeThemesResponse() {
        let json = """
        {
          "anime": [
            {
              "animethemes": [
                {
                  "type": "OP",
                  "slug": "OP1",
                  "sequence": 1,
                  "song": { "title": "Yuusha", "artists": [{ "name": "YOASOBI" }] }
                },
                {
                  "type": "ED",
                  "slug": "ED1",
                  "sequence": 1,
                  "song": { "title": "Anytime Anywhere", "artists": [{ "name": "milet" }] }
                }
              ]
            }
          ]
        }
        """
        let parsed = ThemeNames.parseAnimeThemes(Data(json.utf8))
        XCTAssertEqual(parsed?.openings, ["OP1: Yuusha — YOASOBI"])
        XCTAssertEqual(parsed?.endings, ["ED1: Anytime Anywhere — milet"])
    }

    func testUnairedEpisodesAcrossAiringFinishedAndUnknownShows() throws {
        let airingAt = Date(timeIntervalSince1970: 1_800_000_000)
        let airing = Anime(
            id: 990_001, idMal: nil, isAdult: false,
            title: .init(english: "Airing Show", romaji: "Airing Show", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2026, season: "WINTER",
            status: "RELEASING", averageScore: 84, episodes: 24,
            genres: ["Action"], synonyms: [],
            nextAiringEpisode: .init(episode: 13, airingAt: airingAt.timeIntervalSince1970),
            description: nil
        )
        let finished = show(id: 990_002, title: "Finished Show", year: 2024, season: "SPRING")
        let unknown = Anime(
            id: 990_003, idMal: nil, isAdult: false,
            title: .init(english: "Unknown Count", romaji: "Unknown Count", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2026, season: "SPRING",
            status: "RELEASING", averageScore: 80, episodes: nil,
            genres: ["Adventure"], synonyms: [], nextAiringEpisode: nil, description: nil
        )
        let notYetReleased = Anime(
            id: 990_004, idMal: nil, isAdult: false,
            title: .init(english: "Upcoming Show", romaji: "Upcoming Show", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2027, season: "WINTER",
            status: "NOT_YET_RELEASED", averageScore: nil, episodes: 12,
            genres: ["Fantasy"], synonyms: [], nextAiringEpisode: nil, description: nil
        )

        // Airing show: episodes 1...12 are aired, 13...24 are unaired
        XCTAssertEqual(airing.episodeCount, 12)
        XCTAssertTrue(airing.isEpisodeAired(1))
        XCTAssertTrue(airing.isEpisodeAired(12))
        XCTAssertFalse(airing.isEpisodeAired(13))
        XCTAssertFalse(airing.isEpisodeAired(24))
        XCTAssertTrue(airing.airDateLabel(for: 13).hasPrefix("Airs "))
        XCTAssertEqual(airing.airDateLabel(for: 14), "Not aired yet")
        XCTAssertEqual(BatchSave.saveableCount(for: airing, requestedCount: 24), 12)

        // Finished show: all 12 episodes are aired, 13 is not
        XCTAssertEqual(finished.episodeCount, 12)
        XCTAssertTrue(finished.isEpisodeAired(1))
        XCTAssertTrue(finished.isEpisodeAired(12))
        XCTAssertFalse(finished.isEpisodeAired(13))
        XCTAssertEqual(BatchSave.saveableCount(for: finished, requestedCount: 12), 12)

        // Unknown episode count: episodes remain playable/saveable
        XCTAssertNil(unknown.episodeCount)
        XCTAssertTrue(unknown.isEpisodeAired(1))
        XCTAssertTrue(unknown.isEpisodeAired(50))
        XCTAssertEqual(BatchSave.saveableCount(for: unknown, requestedCount: 15), 15)

        // Not yet released show: 0 aired episodes
        XCTAssertEqual(notYetReleased.episodeCount, 0)
        XCTAssertFalse(notYetReleased.isEpisodeAired(1))
        XCTAssertEqual(BatchSave.saveableCount(for: notYetReleased, requestedCount: 12), 0)

        // Guarded actions: cannot play, save, or mark watched an unaired episode
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let suiteName = "test.unaired.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        defer { suite.removePersistentDomain(forName: suiteName) }

        let history = History(defaults: suite, connected: false)
        history.markWatched(airing, episode: 13)
        XCTAssertFalse(history.watched[airing.id]?.contains(13) ?? false)
        history.markWatched(airing, episode: 12)
        XCTAssertTrue(history.watched[airing.id]?.contains(12) ?? false)
        history.markWatched(unknown, episode: 3)
        XCTAssertTrue(history.watched[unknown.id]?.contains(3) ?? false)

        let library = Library(homeCacheURL: dir.appendingPathComponent("home.json"))
        library.watch(airing, episode: 13)
        XCTAssertNil(library.player)
        XCTAssertFalse(library.modules.needsSource)

        let candidate = StreamCandidate(
            url: URL(string: "https://fcdn.stream/ep13.m3u8")!,
            headers: [:],
            quality: "1080p",
            title: "Test",
            moduleId: "test-mod",
            kind: .hls
        )
        XCTAssertThrowsError(try library.downloads.enqueue(airing, episode: 13, source: candidate, incognito: false))
        library.downloads.save(airing, episodes: [13, 14], incognito: false)
        XCTAssertFalse(library.downloads.resolving)
    }

    func testStatusDecodedFromRealAniListMALAndFallbackResponses() throws {
        XCTAssertTrue(Catalog.fields.contains("status"))

        // 1. Real AniList GraphQL Page response (including NOT_YET_RELEASED with 1 episode & no nextAiringEpisode,
        //    plus an older saved title with no status field).
        let anilistJSON = """
        {
          "data": {
            "Page": {
              "media": [
                {
                  "id": 195200,
                  "idMal": 61234,
                  "isAdult": false,
                  "title": { "english": "Upcoming Movie", "romaji": "Upcoming Movie", "native": null },
                  "coverImage": { "large": null, "extraLarge": null },
                  "bannerImage": null,
                  "format": "MOVIE",
                  "seasonYear": 2027,
                  "status": "NOT_YET_RELEASED",
                  "averageScore": null,
                  "episodes": 1,
                  "genres": ["Action"],
                  "synonyms": [],
                  "nextAiringEpisode": null,
                  "description": null
                },
                {
                  "id": 154587,
                  "idMal": 52991,
                  "isAdult": false,
                  "title": { "english": "Frieren", "romaji": "Sousou no Frieren", "native": null },
                  "coverImage": { "large": null, "extraLarge": null },
                  "bannerImage": null,
                  "format": "TV",
                  "seasonYear": 2023,
                  "status": "FINISHED",
                  "averageScore": 91,
                  "episodes": 28,
                  "genres": ["Adventure"],
                  "synonyms": [],
                  "nextAiringEpisode": null,
                  "description": null
                },
                {
                  "id": 99999,
                  "idMal": null,
                  "isAdult": false,
                  "title": { "english": "Older Saved Title", "romaji": "Older Saved Title", "native": null },
                  "coverImage": { "large": null, "extraLarge": null },
                  "bannerImage": null,
                  "format": "TV",
                  "seasonYear": 2020,
                  "averageScore": 80,
                  "episodes": 12,
                  "genres": ["Drama"],
                  "synonyms": [],
                  "nextAiringEpisode": null,
                  "description": null
                }
              ]
            }
          }
        }
        """
        let anilistItems = try Catalog.decodeMediaPage(Data(anilistJSON.utf8))
        XCTAssertEqual(anilistItems.count, 3)
        XCTAssertEqual(anilistItems[0].status, "NOT_YET_RELEASED")
        XCTAssertEqual(anilistItems[0].episodeCount, 0)
        XCTAssertFalse(anilistItems[0].isEpisodeAired(1))
        XCTAssertEqual(anilistItems[1].status, "FINISHED")
        XCTAssertEqual(anilistItems[1].episodeCount, 28)
        XCTAssertTrue(anilistItems[1].isEpisodeAired(28))
        // Older saved title without status must not be blocked
        XCTAssertNil(anilistItems[2].status)
        XCTAssertEqual(anilistItems[2].episodeCount, 12)
        XCTAssertTrue(anilistItems[2].isEpisodeAired(1))

        // 2. Real Jikan / Tenrai fallback response
        let fallbackJSON = """
        {
          "data": [
            {
              "mal_id": 60001,
              "title": "Upcoming Fallback",
              "title_english": "Upcoming Fallback",
              "title_japanese": null,
              "title_synonyms": [],
              "episodes": 12,
              "year": 2027,
              "season": "winter",
              "score": null,
              "type": "TV",
              "rating": "PG-13",
              "synopsis": null,
              "genres": [{ "name": "Action" }],
              "explicit_genres": [],
              "images": { "jpg": { "image_url": null, "large_image_url": null } },
              "status": "Not yet aired"
            },
            {
              "mal_id": 60002,
              "title": "Airing Fallback",
              "title_english": "Airing Fallback",
              "title_japanese": null,
              "title_synonyms": [],
              "episodes": 24,
              "year": 2026,
              "season": "fall",
              "score": 8.4,
              "type": "TV",
              "rating": "PG-13",
              "synopsis": null,
              "genres": [{ "name": "Fantasy" }],
              "explicit_genres": [],
              "images": { "jpg": { "image_url": null, "large_image_url": null } },
              "status": "Currently Airing"
            },
            {
              "mal_id": 60003,
              "title": "Finished Fallback",
              "title_english": "Finished Fallback",
              "title_japanese": null,
              "title_synonyms": [],
              "episodes": 12,
              "year": 2024,
              "season": "spring",
              "score": 8.0,
              "type": "TV",
              "rating": "PG-13",
              "synopsis": null,
              "genres": [{ "name": "Drama" }],
              "explicit_genres": [],
              "images": { "jpg": { "image_url": null, "large_image_url": null } },
              "status": "Finished Airing"
            }
          ],
          "pagination": { "has_next_page": false }
        }
        """
        let fallbackDecoded = try Fallback.decodeResponse(Data(fallbackJSON.utf8))
        XCTAssertEqual(fallbackDecoded.items.count, 3)
        XCTAssertEqual(fallbackDecoded.items[0].status, "NOT_YET_RELEASED")
        XCTAssertEqual(fallbackDecoded.items[0].episodeCount, 0)
        XCTAssertFalse(fallbackDecoded.items[0].isEpisodeAired(1))
        XCTAssertEqual(fallbackDecoded.items[1].status, "RELEASING")
        XCTAssertEqual(fallbackDecoded.items[2].status, "FINISHED")
        XCTAssertEqual(fallbackDecoded.items[2].episodeCount, 12)
        XCTAssertTrue(fallbackDecoded.items[2].isEpisodeAired(12))

        // 3. Real MAL v2 list response
        let malJSON = """
        {
          "data": [
            {
              "node": { "id": 70001, "title": "MAL Upcoming", "num_episodes": 12, "nsfw": "white", "status": "not_yet_aired" },
              "list_status": { "status": "plan_to_watch", "num_episodes_watched": 0 }
            },
            {
              "node": { "id": 70002, "title": "MAL Airing", "num_episodes": 24, "nsfw": "white", "status": "currently_airing" },
              "list_status": { "status": "watching", "num_episodes_watched": 12 }
            },
            {
              "node": { "id": 70003, "title": "MAL Finished", "num_episodes": 12, "nsfw": "white", "status": "finished_airing" },
              "list_status": { "status": "completed", "num_episodes_watched": 12 }
            }
          ],
          "paging": { "next": null }
        }
        """
        let malDecoded = try JSONDecoder().decode(Trackers.MAL.self, from: Data(malJSON.utf8))
        let trackers = Trackers()
        trackers.applyMAL(malDecoded.data)
        let malUpcoming = try XCTUnwrap(trackers.allMedia.first { $0.idMal == 70001 })
        let malAiring = try XCTUnwrap(trackers.allMedia.first { $0.idMal == 70002 })
        let malFinished = try XCTUnwrap(trackers.allMedia.first { $0.idMal == 70003 })
        XCTAssertEqual(malUpcoming.status, "NOT_YET_RELEASED")
        XCTAssertEqual(malUpcoming.episodeCount, 0)
        XCTAssertFalse(malUpcoming.isEpisodeAired(1))
        XCTAssertEqual(malAiring.status, "RELEASING")
        XCTAssertEqual(malFinished.status, "FINISHED")
        XCTAssertEqual(malFinished.episodeCount, 12)
    }

    func testCaughtUpWatchStateAndStaleContinueWatchingRefresh() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let nextAir = Date().addingTimeInterval(3600 * 48).timeIntervalSince1970
        let airing = Anime(
            id: 991_001, idMal: 81001, isAdult: false,
            title: .init(english: "Caught Up Show", romaji: "Caught Up Show", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2026, season: "WINTER",
            status: "RELEASING", averageScore: 85, episodes: 24,
            genres: ["Action"], synonyms: [],
            nextAiringEpisode: .init(episode: 13, airingAt: nextAir),
            description: nil
        )
        let airingNoDate = Anime(
            id: 991_002, idMal: 81002, isAdult: false,
            title: .init(english: "No Date Airing", romaji: "No Date Airing", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2026, season: "WINTER",
            status: "RELEASING", averageScore: 82, episodes: 24,
            genres: ["Action"], synonyms: [],
            nextAiringEpisode: nil,
            description: nil
        )
        let finished = show(id: 991_003, title: "Finished Show", year: 2024, season: "SPRING")

        let library = Library(homeCacheURL: dir.appendingPathComponent("home.json"))
        library.incognito = false

        // New viewer starts at episode 1
        XCTAssertEqual(library.watchState(for: airing), .play(episode: 1, label: "Watch"))

        // Apply MAL progress = 12 for both airing shows and 12/12 for finished show
        let malJSON = """
        {
          "data": [
            {
              "node": { "id": 81001, "title": "Caught Up Show", "num_episodes": 24, "nsfw": "white", "status": "currently_airing" },
              "list_status": { "status": "watching", "num_episodes_watched": 12 }
            },
            {
              "node": { "id": 81002, "title": "No Date Airing", "num_episodes": 24, "nsfw": "white", "status": "currently_airing" },
              "list_status": { "status": "watching", "num_episodes_watched": 12 }
            }
          ],
          "paging": { "next": null }
        }
        """
        let mal = try JSONDecoder().decode(Trackers.MAL.self, from: Data(malJSON.utf8))
        library.trackers.applyMAL(mal.data)

        // Caught up with air date: button disabled, shows air date, watch() must NOT play ep 1
        let caughtUpState = library.watchState(for: airing)
        if case .caughtUp(let label) = caughtUpState {
            XCTAssertTrue(label.hasPrefix("Airs "), "Expected air date label, got \(label)")
        } else {
            XCTFail("Expected .caughtUp state, got \(caughtUpState)")
        }
        XCTAssertNil(caughtUpState.playableEpisode)
        library.watch(airing)
        XCTAssertNil(library.player)
        XCTAssertFalse(library.modules.needsSource)
        XCTAssertNotNil(library.playbackNotice)

        // Explicit rewatch of an aired episode still works
        library.playbackNotice = nil
        library.watch(airing, episode: 5)
        XCTAssertTrue(library.modules.needsSource || library.player != nil)
        library.modules.needsSource = false

        // Caught up with no air date (episodeInfo fallback = 12 of 24): shows "Caught up"
        XCTAssertEqual(library.watchState(for: airingNoDate, fallbackCount: 12), .caughtUp(label: "Caught up"))

        // Finished show (even after marking last episode watched) behaves like 3b9aa8d -> "Watch" ep 1
        library.activeHistory.markWatched(finished, episode: 12)
        XCTAssertEqual(library.watchState(for: finished), .play(episode: 1, label: "Watch"))

        // Stale Continue Watching title: saved when ep 12 was unaired, refreshed online -> ep 12 is now aired
        let stale = Anime(
            id: 991_004, idMal: nil, isAdult: false,
            title: .init(english: "Stale Show", romaji: "Stale Show", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2026, season: "WINTER",
            status: "RELEASING", averageScore: 84, episodes: 24,
            genres: ["Action"], synonyms: [],
            nextAiringEpisode: .init(episode: 12, airingAt: Date().addingTimeInterval(-3600).timeIntervalSince1970),
            description: nil
        )
        let refreshedAired = Anime(
            id: 991_004, idMal: nil, isAdult: false,
            title: .init(english: "Stale Show", romaji: "Stale Show", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2026, season: "WINTER",
            status: "RELEASING", averageScore: 84, episodes: 24,
            genres: ["Action"], synonyms: [],
            nextAiringEpisode: .init(episode: 13, airingAt: nextAir),
            description: nil
        )
        library.fetchTitleByID = { _ in refreshedAired }
        library.modules.needsSource = false
        await library.refreshAndWatch(stale, episode: 12)
        XCTAssertTrue(library.modules.needsSource || library.player != nil, "Refreshed aired episode should start playback")

        // When refreshed title confirms episode is still unaired, shows a short message instead of failing silently
        library.modules.needsSource = false
        library.playbackNotice = nil
        library.fetchTitleByID = { _ in stale }
        await library.refreshAndWatch(stale, episode: 12)
        XCTAssertFalse(library.modules.needsSource)
        XCTAssertNil(library.player)
        XCTAssertNotNil(library.playbackNotice)
    }

    func testVisualProofBatch1Screens() async throws {
        func snapshot<V: View>(_ view: V, name: String, size: NSSize = NSSize(width: 1120, height: 820)) async throws -> Data {
            let library = Library()
            let host = NSHostingView(rootView: view.environment(library.appearance).preferredColorScheme(.dark).tint(library.appearance.accent))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
            window.contentView = host
            window.setContentSize(size)
            window.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(350))
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
            window.orderOut(nil)
            return data
        }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let nextAir = Date().addingTimeInterval(3600 * 50).timeIntervalSince1970
        let airing = Anime(
            id: -992001, idMal: 92001, isAdult: false,
            title: .init(english: "Airing Test Show", romaji: "Airing Test Show", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2026, season: "WINTER",
            status: "RELEASING", averageScore: 86, episodes: 6,
            genres: ["Action"], synonyms: [],
            nextAiringEpisode: .init(episode: 4, airingAt: nextAir),
            description: "Airing show with episodes 1-3 aired and 4-6 unaired."
        )
        let upcoming = Anime(
            id: -992002, idMal: 92002, isAdult: false,
            title: .init(english: "Upcoming Test Movie", romaji: "Upcoming Test Movie", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "MOVIE", seasonYear: 2027, season: "SPRING",
            status: "NOT_YET_RELEASED", averageScore: nil, episodes: 1,
            genres: ["Adventure"], synonyms: [],
            nextAiringEpisode: nil,
            description: "Not yet released title."
        )

        // 1. Airing show Detail
        let libAiring = Library(homeCacheURL: dir.appendingPathComponent("home1.json"))
        let imgAiring = try await snapshot(Detail(library: libAiring, anime: airing), name: "airing-show.png")
        XCTAssertGreaterThan(imgAiring.count, 5000)

        // 2. Upcoming title Detail
        let libUpcoming = Library(homeCacheURL: dir.appendingPathComponent("home2.json"))
        let imgUpcoming = try await snapshot(Detail(library: libUpcoming, anime: upcoming), name: "upcoming-title.png")
        XCTAssertGreaterThan(imgUpcoming.count, 5000)

        // 3. Caught-up airing show Detail (progress = 3 of 3 aired, next is 4)
        let libCaughtUp = Library(homeCacheURL: dir.appendingPathComponent("home3.json"))
        let malJSON = """
        {
          "data": [
            {
              "node": { "id": 92001, "title": "Airing Test Show", "num_episodes": 6, "nsfw": "white", "status": "currently_airing" },
              "list_status": { "status": "watching", "num_episodes_watched": 3 }
            }
          ],
          "paging": { "next": null }
        }
        """
        let mal = try JSONDecoder().decode(Trackers.MAL.self, from: Data(malJSON.utf8))
        libCaughtUp.trackers.applyMAL(mal.data)
        let imgCaughtUp = try await snapshot(Detail(library: libCaughtUp, anime: airing), name: "caught-up-show.png")
        XCTAssertGreaterThan(imgCaughtUp.count, 5000)
        XCTAssertNotEqual(imgAiring, imgCaughtUp, "Caught-up Detail must visually differ from new-viewer Airing Detail")

        // 4. Real ModuleBrowser Health tab with real ModuleHealth snapshots
        let sampleSources: [(id: String, name: String, outcome: String, height: Int, incomplete: Bool)] = [
            ("test-ready", "Ready Source", "ready", 1080, false),
            ("test-nomatch", "NoMatch Source", "noMatch", 0, false),
            ("test-missing", "Missing Source", "missing", 0, true),
            ("test-empty", "Empty Source", "empty", 0, false),
            ("test-unavail", "Unavailable Source", "unavailable", 0, false),
            ("test-error", "Error Source", "error", 0, false)
        ]
        let testModules = Modules(installed: sampleSources.enumerated().map { idx, s in
            InstalledModule(id: s.id, name: s.name, scriptUrl: "https://fcdn.stream/\(s.id).js", enabled: true, order: idx, scriptPath: "\(s.id).js")
        })
        for s in sampleSources {
            ModuleHealth.shared.record(s.id, s.outcome, incomplete: s.incomplete, height: s.height)
        }
        defer {
            for s in sampleSources { ModuleHealth.shared.clear(s.id) }
        }
        let imgHealth = try await snapshot(ModuleBrowser(modules: testModules, initialTab: .health), name: "health-tab.png", size: NSSize(width: 980, height: 760))
        XCTAssertGreaterThan(imgHealth.count, 5000)
    }
}
