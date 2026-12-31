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

        let library = Library(homeCacheURL: url)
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
}
