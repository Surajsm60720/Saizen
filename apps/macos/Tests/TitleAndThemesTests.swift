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
}
