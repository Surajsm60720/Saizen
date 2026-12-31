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
}
