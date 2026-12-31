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
}
