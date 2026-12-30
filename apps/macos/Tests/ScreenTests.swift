import SwiftUI
import XCTest
@testable import Saizen

final class ScreenTests: XCTestCase {
    func testBiographyFormattingAndSpoilers() {
        let parts = Biography("**Mage**<br>[A friend](https://example.org) &amp; _others_~!Hidden ending!~After").parts
        XCTAssertEqual(parts.map(\.text), ["Mage\nA friend & others", "Hidden ending", "After"])
        XCTAssertEqual(parts.map(\.spoiler), [false, true, false])
        XCTAssertEqual(Biography("~!Unclosed").parts.first?.spoiler, true)
    }

    @MainActor
    func testMALContinueWatching() throws {
        let rows = try JSONDecoder().decode([Trackers.MAL.Row].self, from: Data("""
        [
          {"node":{"id":10,"title":"Example","num_episodes":12,"nsfw":"white"},"list_status":{"status":"watching","num_episodes_watched":4}},
          {"node":{"id":11,"title":"Finished","num_episodes":12,"nsfw":"white"},"list_status":{"status":"completed","num_episodes_watched":12}},
          {"node":{"id":12,"title":"Restricted","nsfw":"black"},"list_status":{"status":"watching","num_episodes_watched":4}}
        ]
        """.utf8))
        let library = Library()
        library.trackers.applyMAL(rows)
        let title = try XCTUnwrap(library.trackers.watching.first)
        XCTAssertEqual(library.trackers.watching.count, 1)
        XCTAssertEqual(library.resumeEpisode(title), 5)
        XCTAssertEqual(library.continueWatching.first { $0.id == title.id }?.episode, 5)
    }

    @MainActor
    func testWindowLayouts() async throws {
        let library = Library()
        library.trending = [try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":42,"title":{"romaji":"Sample"},"coverImage":{},"genres":["Adventure"],"synonyms":[],"episodes":12}
        """.utf8))]
        library.navigate(.settings)
        let original = library.appearance.frosted
        library.appearance.frosted = false
        defer { library.appearance.frosted = original }
        let view = NSHostingView(rootView: RootView(library: library)
            .environment(library.appearance)
            .preferredColorScheme(.dark)
            .tint(library.appearance.accent))
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .resizable],
                              backing: .buffered, defer: false)
        window.contentView = view
        var rendered = Set<Data>()
        func capture(_ name: String, size: NSSize) async throws {
            try await Task.sleep(for: .milliseconds(200))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.bounds.size, size, name)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertTrue(rendered.insert(data).inserted, "Repeated image for \(name)")
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            attachment.name = "\(name)-\(Int(size.width)).png"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        for size in [NSSize(width: 720, height: 540), NSSize(width: 1180, height: 800)] {
            window.setContentSize(size)
            library.navigate(.settings)
            for pane in [Preferences.Pane.appearance, .sync, .playback] {
                library.preferencesPane = pane
                try await capture(pane.rawValue, size: size)
            }
            for section in [Section.home, .search, .downloads] {
                library.navigate(section)
                try await capture(section.rawValue, size: size)
            }
            if ProcessInfo.processInfo.environment["SAIZEN_LIVE_CHECKS"] == "1" {
                let info = try await TitleInfo.load(154587)
                let character = try XCTUnwrap(info.people("Characters").first)
                let actor = try XCTUnwrap(info.people("Voice actors").first)
                library.openPerson(character)
                try await Task.sleep(for: .seconds(2))
                try await capture("Character", size: size)
                library.openPerson(actor)
                try await Task.sleep(for: .seconds(2))
                try await capture("Voice actor", size: size)
                library.back()
                XCTAssertEqual(library.person?.id, character.id)
            }
        }
    }

    @MainActor
    func testPrivateSearchAndNavigation() throws {
        try XCTSkipUnless(Bundle.main.bundleIdentifier == "app.saizen.mac.tests")
        let library = Library()
        let original = library.query
        let filters = library.filters
        let privateMode = library.incognito
        defer {
            library.incognito = false
            library.query = original
            library.filters = filters
            library.incognito = privateMode
        }
        library.incognito = false
        library.navigate(.search)
        library.query = "Sample"
        library.filters.genres = ["Action"]
        XCTAssertEqual(Library().query, "Sample")
        library.incognito = true
        XCTAssertTrue(library.query.isEmpty)
        library.query = "Private"
        library.filters.genres = ["Adventure"]
        library.incognito = false
        XCTAssertEqual(library.query, "Sample")
        XCTAssertEqual(library.filters.genres, ["Action"])
        library.openModulesForPlayback()
        library.back()
        XCTAssertEqual(library.section, .search)
        XCTAssertEqual(library.query, "Sample")
    }

    @MainActor
    func testCatalogSelection() {
        let normal = Modules()
        let adult = Modules(adult: true)
        let entries = [true, false].map { restricted in
            ModuleCatalogEntry(id: UUID().uuidString, sourceName: "Fixture", scriptUrl: "https://example.org/test.js",
                               status: "active", type: "anime", nsfw: restricted)
        }
        var invalid = entries[0]
        invalid.scriptUrl = "http://example.org/test.js"
        XCTAssertEqual(normal.eligible(entries + [invalid]).map(\.id), [entries[1].id])
        XCTAssertEqual(adult.eligible(entries + [invalid]).map(\.id), [entries[0].id])
    }
}
