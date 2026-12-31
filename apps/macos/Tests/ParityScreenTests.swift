import SwiftUI
import XCTest
@testable import Saizen

/// Renders Modules, Downloads, Adult, the sheets and the player. Fixtures stay in memory: nothing is
/// installed, queued or written to the person's data.
@MainActor
final class ParityScreenTests: XCTestCase {
    /// Any separate test sandbox, never the person's own app.
    static var isTestBundle: Bool {
        let id = Bundle.main.bundleIdentifier ?? ""
        return id.hasPrefix("app.saizen.mac.") && id != "app.saizen.mac"
    }

    private let sizes = [NSSize(width: 720, height: 540), NSSize(width: 1180, height: 800), NSSize(width: 1180, height: 1600)]

    private func sample() throws -> Anime {
        try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":154587,"idMal":52991,"title":{"romaji":"Sousou no Frieren","english":"Frieren: Beyond Journey’s End"},
         "coverImage":{},"genres":["Adventure"],"synonyms":[],"episodes":28,"format":"TV","seasonYear":2023}
        """.utf8))
    }

    private func jobs() throws -> [SaizenDownloadRecord] {
        let rows: [[String: Any]] = [
            ["status": "downloading", "episode": 5, "progress": 0.42, "size": 412_000_000, "downloaded": 173_000_000, "speed": 4_200_000],
            ["status": "paused", "episode": 6, "progress": 0.1, "size": 0, "downloaded": 41_000_000, "speed": 0],
            ["status": "failed", "episode": 7, "progress": 0.3, "size": 400_000_000, "downloaded": 120_000_000, "speed": 0, "error": "The source stopped responding."],
            ["status": "completed", "episode": 1, "progress": 1, "size": 412_000_000, "downloaded": 412_000_000, "speed": 0, "episodeTitle": "The Journey’s End"],
            ["status": "completed", "episode": 2, "progress": 1, "size": 398_000_000, "downloaded": 398_000_000, "speed": 0],
            ["status": "completed", "episode": 3, "progress": 1, "size": 405_000_000, "downloaded": 405_000_000, "speed": 0, "mediaId": 21, "seriesTitle": "One Piece"],
        ]
        return try rows.enumerated().map { index, row in
            var base: [String: Any] = [
                "id": "fixture-\(index)", "mediaId": 154587, "seriesTitle": "Sousou no Frieren", "seasonLabel": "",
                "source": "https://example.org/video.mp4", "kind": "http", "hash": "", "name": "", "date": 1_700_000_000 + Double(index),
                "files": 1, "resolution": "1080p", "sourceLabel": "Fixture"
            ]
            base.merge(row) { $1 }
            return try JSONDecoder().decode(SaizenDownloadRecord.self, from: JSONSerialization.data(withJSONObject: base))
        }
    }

    private func host<V: View>(_ view: V, library: Library) -> (NSWindow, NSHostingView<some View>) {
        let hosting = NSHostingView(rootView: view
            .environment(library.appearance)
            .preferredColorScheme(.dark)
            .tint(library.appearance.accent))
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = hosting
        return (window, hosting)
    }

    private func capture(_ view: NSView, _ name: String, wait: Double = 0.6, layer: Bool = false) async throws {
        try await Task.sleep(for: .seconds(wait))
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        if layer, let root = view.layer, let context = NSGraphicsContext(bitmapImageRep: bitmap) {
            // cacheDisplay can't draw a tree that holds an AVPlayerLayer; the layer render skips only the video.
            context.cgContext.translateBy(x: 0, y: view.bounds.height * bitmap.size.height / view.bounds.height)
            context.cgContext.scaleBy(x: CGFloat(bitmap.pixelsWide) / view.bounds.width, y: -CGFloat(bitmap.pixelsHigh) / view.bounds.height)
            root.render(in: context.cgContext)
        } else {
            view.cacheDisplay(in: view.bounds, to: bitmap)
        }
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        attachment.name = "\(name)-\(Int(view.bounds.width))x\(Int(view.bounds.height)).png"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let match = view as? T { return match }
        for child in view.subviews { if let found = find(type, in: child) { return found } }
        return nil
    }

    private func segmented(in view: NSView, first: String) -> NSSegmentedControl? {
        if let control = view as? NSSegmentedControl, control.label(forSegment: 0) == first { return control }
        for child in view.subviews { if let found = segmented(in: child, first: first) { return found } }
        return nil
    }

    func testScreens() async throws {
        try XCTSkipUnless(Self.isTestBundle)
        let library = Library()
        let original = library.appearance.frosted
        library.appearance.frosted = false
        defer { library.appearance.frosted = original }
        let (window, view) = host(RootView(library: library), library: library)
        _ = window
        for size in sizes {
            window.setContentSize(size)
            library.navigate(.modules)
            try await capture(view, "Modules installed", wait: 1)
            if let picker = segmented(in: view, first: "Installed") {
                picker.selectedSegment = 1
                picker.sendAction(picker.action, to: picker.target)
                if ProcessInfo.processInfo.environment["SAIZEN_LIVE_CHECKS"] == "1" || !library.modules.catalog.isEmpty {
                    for _ in 0..<40 where library.modules.loading || library.modules.catalog.isEmpty {
                        try await Task.sleep(for: .milliseconds(250))
                    }
                }
                try await capture(view, "Modules browse", wait: 1)
                picker.selectedSegment = 2
                picker.sendAction(picker.action, to: picker.target)
                try await capture(view, "Modules health")
            }
            library.navigate(.downloads)
            try await Task.sleep(for: .milliseconds(300))
            library.downloads.jobs = try jobs()
            library.downloads.status = "Finding sources for 3 episodes…"
            library.downloads.resolving = true
            try await capture(view, "Downloads")
            library.downloads.resolving = false
            library.downloads.status = ""
            library.downloads.jobs = []
            try await capture(view, "Downloads empty")
            library.downloads.refresh()
        }
    }

    func testAdultScreens() async throws {
        try XCTSkipUnless(Self.isTestBundle)
        let library = Library()
        let adult = library.adultMode
        let incognito = library.incognito
        defer { library.adultMode = adult; library.incognito = incognito }
        library.adultMode = true
        let (window, view) = host(RootView(library: library), library: library)
        _ = window
        for size in sizes {
            window.setContentSize(size)
            library.navigate(.adult)
            try await capture(view, "Adult", wait: 1)
            library.navigate(.adultModules)
            try await capture(view, "Adult modules", wait: 1)
        }
        library.navigate(.home)
    }

    func testSheets() async throws {
        try XCTSkipUnless(Self.isTestBundle)
        let library = Library()
        let anime = try sample()
        let sheets: [(String, AnyView)] = [
            ("Save episodes", AnyView(BatchSave(library: library, anime: anime, count: 28))),
            ("Source picker", AnyView(SourcePicker(library: library, anime: anime, episode: 1))),
            ("List editor", AnyView(ListEntrySheet(library: library, anime: anime, entry: ListEntry()))),
            ("Collections", AnyView(CollectionSheet(collections: library.collections, anime: anime))),
            ("Add module", AnyView(AddModuleSheet(modules: library.modules))),
            ("Extra catalogs", AnyView(CatalogSheet(modules: library.modules))),
        ]
        for (name, sheet) in sheets {
            let (window, view) = host(sheet, library: library)
            window.setContentSize(view.fittingSize)
            try await capture(view, name, wait: name == "Source picker" ? 2 : 0.8)
            window.contentView = nil
        }
    }

    func testPlayerStates() async throws {
        try XCTSkipUnless(Self.isTestBundle)
        let library = Library()
        let anime = try sample()
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let history = History(defaults: defaults)
        let frosted = library.appearance.frosted
        library.appearance.frosted = false
        defer { library.appearance.frosted = frosted }
        let (window, view) = host(RootView(library: library), library: library)
        _ = window
        defer { library.stop() }
        for size in sizes {
            window.setContentSize(size)
            let finding = Playback(anime: anime, episode: 3, history: history)
            library.player = finding
            try await capture(view, "Player finding sources")
            library.stop()

            let failing = Playback(anime: anime, episode: 3, history: history)
            library.player = failing
            failing.play(StreamCandidate(url: URL(string: "https://127.0.0.1:9/missing.mp4")!, moduleId: "fixture", kind: .mp4))
            for _ in 0..<40 where failing.error == nil { try await Task.sleep(for: .milliseconds(100)) }
            try await capture(view, "Player error")
            library.stop()

            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "sample-test", withExtension: "mp4"))
            let playing = Playback(anime: anime, episode: 3, history: history)
            playing.player.isMuted = true
            library.player = playing
            playing.play(StreamCandidate(url: url, quality: "1080p", moduleId: "fixture", kind: .mp4))
            for _ in 0..<80 where !playing.loaded { try await Task.sleep(for: .milliseconds(50)) }
            XCTAssertTrue(playing.loaded)
            playing.player.pause()
            playing.seek(to: 1)
            // Offscreen capture can't draw the video layer, so hide it to check the controls around it.
            let surface = try XCTUnwrap(find(VideoView.self, in: view))
            surface.isHidden = true
            try await capture(view, "Player paused")
            surface.isHidden = false
            library.stop()
            XCTAssertNil(playing.player.currentItem)
        }
    }
}
