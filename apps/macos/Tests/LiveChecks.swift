import XCTest
@testable import Saizen

final class LiveChecks: XCTestCase {
    func testCatalog() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SAIZEN_LIVE_CHECKS"] == "1")
        let fallback = try await Fallback.search("Frieren", filters: SearchFilters(), page: 1)
        XCTAssertFalse(fallback.items.isEmpty)
        var filters = SearchFilters()
        filters.format = "TV"
        filters.genres = ["Adventure"]
        filters.year = 2023
        let page = try await Catalog.searchPage(term: "Frieren", filters: filters, page: 1)
        let anime = try XCTUnwrap(page.items.first)
        let info = try await TitleInfo.load(anime.id)
        XCTAssertFalse(info.characters.edges.isEmpty)
        XCTAssertFalse(info.staff.edges.isEmpty)
        XCTAssertFalse(info.sourceMaterial.isEmpty)
        let character = try XCTUnwrap(info.people("Characters").first)
        let voice = try XCTUnwrap(info.people("Voice actors").first)
        let profile = try await PersonProfile.Profile.load(character)
        let staff = try await PersonProfile.Profile.load(voice)
        XCTAssertFalse(profile.media?.edges.isEmpty ?? true)
        XCTAssertFalse(staff.characters?.edges.isEmpty ?? true)
        XCTAssertFalse(staff.staffMedia?.edges.isEmpty ?? true)
        XCTAssertEqual(Set(staff.credits.map(\.id)).count, staff.credits.count)
        let metadata = await EpisodeInfo.load(anime.id)
        print("METADATA", anime.name, info.characters.edges.count, info.staff.edges.count, metadata?.episodes.count ?? 0)
        let title = try await Catalog.byID(anime.id)
        XCTAssertEqual(title.id, anime.id)
        let matched = try await Catalog.matchingMAL([try XCTUnwrap(anime.idMal)])
        XCTAssertTrue(matched.contains { $0.id == anime.id })
        let seasonal = try await Catalog.fetch(.seasonal)
        XCTAssertFalse(seasonal.isEmpty)
    }
}
