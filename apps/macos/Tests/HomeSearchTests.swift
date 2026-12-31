import XCTest
@testable import Saizen

@MainActor
final class HomeSearchTests: XCTestCase {
    private func sampleAnime(
        id: Int,
        idMal: Int? = nil,
        title: String = "Sample",
        genres: [String] = [],
        status: String? = "FINISHED",
        isAdult: Bool = false
    ) -> Anime {
        Anime(
            id: id,
            idMal: idMal,
            isAdult: isAdult,
            title: .init(english: title, romaji: title, native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil,
            format: "TV",
            seasonYear: 2024,
            season: "FALL",
            status: status,
            averageScore: 85,
            episodes: 12,
            genres: genres,
            synonyms: [],
            nextAiringEpisode: nil,
            description: nil
        )
    }

    func testDeriveTopGenresRanksAndExcludesRestricted() {
        let items = [
            sampleAnime(id: 1, genres: ["Fantasy", "Adventure"]),
            sampleAnime(id: 2, genres: ["Fantasy", "Drama"]),
            sampleAnime(id: 3, genres: ["Adventure", "Drama"]),
            sampleAnime(id: 4, genres: ["Action", "Hentai"]),
            sampleAnime(id: 5, genres: ["Action"], isAdult: true)
        ]
        XCTAssertEqual(Trackers.deriveTopGenres(from: items, limit: 3), ["Adventure", "Drama", "Fantasy"])
        XCTAssertEqual(Trackers.deriveTopGenres(from: items, limit: 2), ["Adventure", "Drama"])
    }

    func testFilterPrequelsSequelsExcludesListedUnreleasedAndAdult() {
        let sequel = sampleAnime(id: 101, idMal: 201, title: "Sequel")
        let prequel = sampleAnime(id: 102, idMal: 202, title: "Prequel")
        let alreadyOnList = sampleAnime(id: 103, idMal: 203, title: "Listed")
        let malMatch = sampleAnime(id: 104, idMal: 204, title: "MAL Listed")
        let unreleased = sampleAnime(id: 105, title: "Upcoming", status: "NOT_YET_RELEASED")
        let spinOff = sampleAnime(id: 106, title: "SpinOff")
        let adult = sampleAnime(id: 107, title: "Adult", isAdult: true)

        let out = Catalog.filterPrequelsSequels(
            edges: [
                ("SEQUEL", sequel),
                ("PREQUEL", prequel),
                ("SEQUEL", sequel), // duplicate
                ("SEQUEL", alreadyOnList),
                ("PREQUEL", malMatch),
                ("SEQUEL", unreleased),
                ("SPIN_OFF", spinOff),
                ("SEQUEL", adult)
            ],
            excluding: [103],
            excludingMal: [204]
        )

        XCTAssertEqual(out.map(\.id), [101, 102])
    }

    func testHomeCacheRoundTripAndOfflineHydration() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("home-cache.json")

        let a = sampleAnime(id: 154587, title: "Frieren", genres: ["Fantasy"])
        let b = sampleAnime(id: 21, title: "One Piece", genres: ["Adventure"])
        let adult = sampleAnime(id: 999, title: "Adult", isAdult: true)
        let cache = HomeCache(
            trending: [a, adult],
            popular: [b],
            topRated: [a],
            topGenres: ["Fantasy", "Adventure"],
            genrePicks: [b],
            prequelsSequels: [a]
        )
        cache.save(to: url)

        let loaded = HomeCache.load(from: url)
        XCTAssertEqual(loaded?.trending.map(\.id), [154587])
        XCTAssertEqual(loaded?.topGenres, ["Fantasy", "Adventure"])
        XCTAssertEqual(loaded?.genrePicks.map(\.id), [21])
        XCTAssertEqual(loaded?.prequelsSequels.map(\.id), [154587])

        let isolated = Trackers(signedIn: [], loadedProviders: [], tokenStore: .init(read: { _ in nil }, delete: { _ in }), defaults: nil)
        let library = Library(homeCacheURL: url, trackers: isolated, defaults: nil)
        XCTAssertTrue(library.homeCached)
        XCTAssertEqual(library.trending.map(\.id), [154587])
        XCTAssertEqual(library.topGenres, ["Fantasy", "Adventure"])
        XCTAssertEqual(library.prequelsSequels.map(\.id), [154587])
    }

    func testFallbackFiltersBeforePagination() async throws {
        let pages: [Int: ([Anime], Bool)] = [
            1: ([
                sampleAnime(id: -1, idMal: 1, genres: ["Comedy"]),
                sampleAnime(id: -2, idMal: 2, genres: ["Action"])
            ], true),
            2: ([
                sampleAnime(id: -3, idMal: 3, genres: ["Fantasy", "Drama"]),
                sampleAnime(id: -4, idMal: 4, genres: ["Fantasy"])
            ], true),
            3: ([
                sampleAnime(id: -5, idMal: 5, genres: ["Fantasy", "Adventure"]),
                sampleAnime(id: -6, idMal: 6, genres: ["Fantasy"])
            ], false)
        ]

        var filters = SearchFilters()
        filters.genres = ["Fantasy"]
        filters.season = "FALL"

        let page1 = try await Fallback.search("", filters: filters, page: 1, perPage: 3) { p in
            pages[p] ?? ([], false)
        }
        XCTAssertEqual(page1.items.map(\.id), [-3, -4, -5])
        XCTAssertTrue(page1.more)

        let page2 = try await Fallback.search("", filters: filters, page: 2, perPage: 3) { p in
            pages[p] ?? ([], false)
        }
        XCTAssertEqual(page2.items.map(\.id), [-6])
        XCTAssertFalse(page2.more)
    }

    func testCollectFilteredPagesCrossesPagesForMembership() async throws {
        let myList: Set<Int> = [20, 30, 31]
        let pages: [Int: ([Anime], Bool)] = [
            1: ([sampleAnime(id: 10), sampleAnime(id: 11)], true),
            2: ([sampleAnime(id: 20), sampleAnime(id: 21)], true),
            3: ([sampleAnime(id: 30), sampleAnime(id: 31)], true),
            4: ([sampleAnime(id: 40)], false)
        ]

        let batch = try await Library.collectFilteredPages(
            startPage: 1,
            existingIDs: [],
            minCount: 3,
            maxPages: 5,
            include: { myList.contains($0.id) },
            fetchPage: { p in pages[p] ?? ([], false) }
        )

        XCTAssertEqual(batch.items.map(\.id), [20, 30, 31])
        XCTAssertEqual(batch.lastPage, 3)
        XCTAssertTrue(batch.more)
    }

    func testPrequelsSequelsSeedOrderIsStableAndDeterministic() throws {
        let trackers = Trackers(
            signedIn: [.mal],
            loadedProviders: [.mal],
            tokenStore: .init(read: { _ in nil }, delete: { _ in }),
            defaults: nil
        )
        let rowsJSON = (1...50).map { i in
            let status = i % 3 == 0 ? "watching" : (i % 2 == 0 ? "completed" : "plan_to_watch")
            let score = (i % 10) + 1
            return """
            {
              "node": { "id": \(i), "title": "Show \(i)", "num_episodes": 12, "nsfw": "white", "status": "finished_airing" },
              "list_status": { "status": "\(status)", "num_episodes_watched": 4, "score": \(score) }
            }
            """
        }.joined(separator: ",")
        let mal = try JSONDecoder().decode(Trackers.MAL.self, from: Data("""
        {"data":[\(rowsJSON)],"paging":{"next":null}}
        """.utf8))
        trackers.applyMAL(mal.data)

        let media = (1...50).map { sampleAnime(id: $0, idMal: $0, title: "Show \($0)") }
        let first = Library.prioritizedSuggestionSeedIDs(from: media, trackers: trackers)
        XCTAssertEqual(first.count, 40)
        // Must be identical across shuffled inputs
        for _ in 0..<5 {
            let next = Library.prioritizedSuggestionSeedIDs(from: media.shuffled(), trackers: trackers)
            XCTAssertEqual(next, first)
        }
        // Watching shows (divisible by 3) must come before completed/plan_to_watch
        XCTAssertEqual(first.first, 9) // watching (divisible by 3) with highest score 10
    }

    func testSignOutClearsSavedSuggestionsFromMemoryAndDisk() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("home-cache.json")

        let a = sampleAnime(id: 154587, title: "Frieren", genres: ["Fantasy"])
        let b = sampleAnime(id: 21, title: "One Piece", genres: ["Adventure"])
        HomeCache(
            trending: [a],
            popular: [b],
            topRated: [a],
            topGenres: ["Fantasy", "Adventure"],
            genrePicks: [b],
            prequelsSequels: [a]
        ).save(to: url)

        var deletedProviders: [Provider] = []
        let isolatedTrackers = Trackers(
            signedIn: [.aniList],
            loadedProviders: [.aniList],
            tokenStore: .init(read: { _ in nil }, delete: { deletedProviders.append($0) }),
            defaults: nil
        )
        let library = Library(homeCacheURL: url, trackers: isolatedTrackers, defaults: nil)
        XCTAssertEqual(library.topGenres, ["Fantasy", "Adventure"])
        XCTAssertEqual(library.genrePicks.map(\.id), [21])
        XCTAssertEqual(library.prequelsSequels.map(\.id), [154587])

        // Disconnect triggers personalization cleanup in memory and on disk without touching real Keychain
        library.trackers.disconnect(.aniList)
        await library.loadPersonalization()

        XCTAssertEqual(deletedProviders, [.aniList])
        XCTAssertTrue(library.topGenres.isEmpty)
        XCTAssertTrue(library.genrePicks.isEmpty)
        XCTAssertTrue(library.prequelsSequels.isEmpty)

        let disk = try XCTUnwrap(HomeCache.load(from: url))
        XCTAssertEqual(disk.trending.map(\.id), [154587], "Public Home rails stay cached")
        XCTAssertTrue(disk.topGenres.isEmpty)
        XCTAssertTrue(disk.genrePicks.isEmpty)
        XCTAssertTrue(disk.prequelsSequels.isEmpty)
    }

    func testPersonalizationPreservesSavedDataWhenNotLoadedOrOfflineAndClearsWhenReallyEmpty() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("home-cache.json")

        let a = sampleAnime(id: 154587, title: "Frieren", genres: ["Fantasy"])
        let b = sampleAnime(id: 21, title: "One Piece", genres: ["Adventure"])
        let seedCache = HomeCache(
            trending: [a],
            popular: [b],
            topRated: [a],
            topGenres: ["Fantasy", "Adventure"],
            genrePicks: [b],
            prequelsSequels: [a]
        )

        // 1. Just launched / offline / failed tracker load: signedIn has .aniList, loadedProviders is empty.
        // Saved personalization MUST stay intact on screen and on disk.
        seedCache.save(to: url)
        let notLoadedTrackers = Trackers(
            signedIn: [.aniList],
            loadedProviders: [],
            tokenStore: .init(read: { _ in nil }, delete: { _ in }),
            defaults: nil
        )
        let launchLibrary = Library(homeCacheURL: url, trackers: notLoadedTrackers, defaults: nil)
        await launchLibrary.loadPersonalization()

        XCTAssertEqual(launchLibrary.topGenres, ["Fantasy", "Adventure"])
        XCTAssertEqual(launchLibrary.genrePicks.map(\.id), [21])
        XCTAssertEqual(launchLibrary.prequelsSequels.map(\.id), [154587])
        let diskAfterLaunch = try XCTUnwrap(HomeCache.load(from: url))
        XCTAssertEqual(diskAfterLaunch.topGenres, ["Fantasy", "Adventure"])
        XCTAssertEqual(diskAfterLaunch.genrePicks.map(\.id), [21])
        XCTAssertEqual(diskAfterLaunch.prequelsSequels.map(\.id), [154587])

        // 2. Partial failure: two providers signed in, only MAL loaded (with MAL-only rows, id < 0 and no genres),
        // AniList failed. Saved personalization (including prequelsSequels) MUST stay intact on screen and on disk.
        let partialTrackers = Trackers(
            signedIn: [.aniList, .mal],
            loadedProviders: [.mal],
            tokenStore: .init(read: { _ in nil }, delete: { _ in }),
            defaults: nil
        )
        let malRows = try JSONDecoder().decode(Trackers.MAL.self, from: Data("""
        {"data":[{"node":{"id":5114,"title":"FMAB","num_episodes":64,"nsfw":"white","status":"finished_airing"},"list_status":{"status":"completed","num_episodes_watched":64,"score":10}}],"paging":{"next":null}}
        """.utf8))
        partialTrackers.applyMAL(malRows.data)
        let partialLibrary = Library(homeCacheURL: url, trackers: partialTrackers, defaults: nil)
        await partialLibrary.loadPersonalization()

        XCTAssertEqual(partialLibrary.topGenres, ["Fantasy", "Adventure"])
        XCTAssertEqual(partialLibrary.genrePicks.map(\.id), [21])
        XCTAssertEqual(partialLibrary.prequelsSequels.map(\.id), [154587])
        let diskAfterPartial = try XCTUnwrap(HomeCache.load(from: url))
        XCTAssertEqual(diskAfterPartial.topGenres, ["Fantasy", "Adventure"])
        XCTAssertEqual(diskAfterPartial.genrePicks.map(\.id), [21])
        XCTAssertEqual(diskAfterPartial.prequelsSequels.map(\.id), [154587])

        // 3. Really empty: all signed-in providers loaded successfully with 0 kept titles.
        // Saved personalization SHOULD clear on screen and on disk while keeping public rails.
        let emptyTrackers = Trackers(
            signedIn: [.aniList],
            loadedProviders: [.aniList],
            tokenStore: .init(read: { _ in nil }, delete: { _ in }),
            defaults: nil
        )
        let emptyLibrary = Library(homeCacheURL: url, trackers: emptyTrackers, defaults: nil)
        await emptyLibrary.loadPersonalization()

        XCTAssertTrue(emptyLibrary.topGenres.isEmpty)
        XCTAssertTrue(emptyLibrary.genrePicks.isEmpty)
        XCTAssertTrue(emptyLibrary.prequelsSequels.isEmpty)
        let diskAfterEmpty = try XCTUnwrap(HomeCache.load(from: url))
        XCTAssertEqual(diskAfterEmpty.trending.map(\.id), [154587])
        XCTAssertTrue(diskAfterEmpty.topGenres.isEmpty)
        XCTAssertTrue(diskAfterEmpty.genrePicks.isEmpty)
        XCTAssertTrue(diskAfterEmpty.prequelsSequels.isEmpty)
    }
}
