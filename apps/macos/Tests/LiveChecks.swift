import SwiftUI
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

        // Live check for an upcoming title discovered at runtime.
        var upcomingFilters = SearchFilters()
        upcomingFilters.status = "NOT_YET_RELEASED"
        upcomingFilters.sort = "POPULARITY_DESC"
        let upcomingPage = try await Catalog.searchPage(term: "", filters: upcomingFilters, page: 1)
        let upcoming = try XCTUnwrap(upcomingPage.items.first, "Expected at least one upcoming title from AniList")
        XCTAssertEqual(upcoming.status, "NOT_YET_RELEASED")
        XCTAssertEqual(upcoming.episodeCount, 0)
        XCTAssertFalse(upcoming.isEpisodeAired(1))
        let upcomingByID = try await Catalog.byID(upcoming.id)
        XCTAssertEqual(upcomingByID.status, "NOT_YET_RELEASED")
        XCTAssertEqual(upcomingByID.episodeCount, 0)
        XCTAssertFalse(upcomingByID.isEpisodeAired(1))

        // Live franchise batching counts for Attack on Titan (16498) and Frieren (154587)
        for id in [16498, 154587] {
            let root = try await Catalog.byID(id)
            let info = try await TitleInfo.load(id)
            var batchedRequests = 0
            var expandedNodes = 0
            let franchise = await TitleInfo.loadFranchise(
                root: root,
                seedEdges: info.relations.edges,
                useCache: false,
                fetchBatch: { ids in
                    batchedRequests += 1
                    expandedNodes += ids.count
                    return try await TitleInfo.loadRelationsBatch(ids)
                }
            )
            print("FRANCHISE_COUNTS id=\(id) batchedRequests=\(batchedRequests) oldPerNodeRequests=\(expandedNodes) titles=\(franchise.count) ids=\(franchise.map(\.id))")
            XCTAssertFalse(franchise.isEmpty)
            XCTAssertLessThanOrEqual(batchedRequests, 3)
            if id == 16498 {
                XCTAssertLessThan(batchedRequests, expandedNodes, "Batched AoT traversal should use far fewer requests than per-node")
            }
        }
    }

    /// Test all, on two sources installed only for this check in the tests' own sandbox.
    @MainActor
    func testSources() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SAIZEN_LIVE_CHECKS"] == "1")
        try XCTSkipIf(!ModuleStore.shared.list().isEmpty, "Leaves installed sources alone")
        let modules = Modules()
        await modules.load()
        let wanted = modules.catalog.filter { ["anihq", "allmanga"].contains($0.id) }
        try XCTSkipIf(wanted.isEmpty, "Catalog unavailable")
        await modules.install(wanted)
        defer { for module in modules.installed { modules.change(module, remove: true) } }
        // A short name has to find a source's longer one.
        for query in ["Frieren", "Frieren: Beyond Journey's End", "No such title zzqx"] {
            modules.test(modules.installed, query: query)
            XCTAssertEqual(modules.testing.count, wanted.count)
            for _ in 0..<240 where !modules.testing.isEmpty { try await Task.sleep(for: .milliseconds(500)) }
            XCTAssertTrue(modules.testing.isEmpty)
            for module in modules.installed {
                let result = try XCTUnwrap(modules.results[module.id])
                print("TEST SOURCE", query, "|", module.name, result.ok, result.message)
                if query.hasPrefix("No such") { XCTAssertFalse(result.ok) }
            }
        }
        for size in [NSSize(width: 1180, height: 800), NSSize(width: 720, height: 540)] {
            let library = Library()
            let view = NSHostingView(rootView: ModuleBrowser(modules: modules).environment(library.appearance)
                .preferredColorScheme(.dark).tint(library.appearance.accent))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
            window.contentView = view
            window.setContentSize(size)
            try await Task.sleep(for: .seconds(1))
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let picture = XCTAttachment(data: try XCTUnwrap(bitmap.representation(using: .png, properties: [:])), uniformTypeIdentifier: "public.png")
            picture.name = "Tested sources \(Int(size.width)).png"
            picture.lifetime = .keepAlways
            add(picture)
        }
        modules.test(modules.installed, query: "Frieren")
        modules.stopTesting()
        XCTAssertTrue(modules.testing.isEmpty)
    }
}
