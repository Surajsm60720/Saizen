import SwiftUI
import XCTest
@testable import Saizen

final class ScreenTests: XCTestCase {
    func testSpoilersAcrossLabelledLines() {
        let bio = Biography("""
        __Devil Fruit:__ Gomu Gomu no Mi
        ~!__True Devil Fruit:__ Hito Hito no Mi
        __True Devil Fruit Type:__ Mythical Zoan!~
        __Bounty:__ ~!3,000,000,000!~

        Captain of the Straw Hats.
        """)
        XCTAssertEqual(bio.facts.filter { !$0.spoiler }.map(\.value), ["Gomu Gomu no Mi"])
        XCTAssertEqual(bio.facts.filter(\.spoiler).map(\.value), ["3,000,000,000"])
        XCTAssertEqual(bio.parts.filter { !$0.spoiler }.map(\.text), ["Captain of the Straw Hats."])
        XCTAssertTrue(bio.parts.first { $0.spoiler }?.text.contains("Mythical Zoan") == true)
        let speech = Biography("She says \"Nya~!\" a lot. ~!She is a spy!~")
        XCTAssertEqual(speech.parts.map(\.text), ["She says \"Nya~!\" a lot.", "She is a spy"])
        XCTAssertEqual(speech.parts.map(\.spoiler), [false, true])
        XCTAssertEqual(Biography("I <3 her ~!she dies> later!~ end").parts.map(\.spoiler), [false, true, false])
    }

    func testBiographyFormattingAndSpoilers() {
        let parts = Biography("**Mage**<br>[A friend](https://example.org) &amp; _others_~!Hidden ending!~After").parts
        XCTAssertEqual(parts.map(\.text), ["Mage\nA friend & others", "Hidden ending", "After"])
        XCTAssertEqual(parts.map(\.spoiler), [false, true, false])
        XCTAssertEqual(Biography("~!Unclosed").parts.first?.spoiler, true)
    }

    func testBiographyFactsAndLinks() {
        let raw = """
        __Height:__ 157 cm
        **Age:** ~!1000+!~

        [Twitter](https://twitter.com/example) | [Profile (Agency)](https://agency.example.jp/p?id=1)

        Frieren is [Fern](https://anilist.co/character/183965)'s master in _Sousou no Frieren_ ([source](https://example.org/a)).

        **Non-anime roles:**
        - Femirins - Game (VG)
        * Second - Game (VG)
        """
        let bio = Biography(raw)
        XCTAssertEqual(bio.facts, [.init(label: "Height", value: "157 cm"), .init(label: "Age", value: "1000+", spoiler: true)])
        XCTAssertEqual(bio.links.map(\.title), ["Twitter", "Profile (Agency)"])
        XCTAssertEqual(bio.links.first?.url.host, "twitter.com")
        XCTAssertEqual(bio.parts.map(\.text), ["""
        Frieren is Fern's master in Sousou no Frieren (source).

        Non-anime roles:
        • Femirins - Game (VG)
        • Second - Game (VG)
        """])
        XCTAssertFalse(bio.parts.contains { $0.text.contains("|") || $0.text.contains("__") || $0.text.contains("](") })
    }

    func testPartialBirthdays() {
        let locale = Locale(identifier: "en_US")
        XCTAssertEqual(PartialDate(year: 1990, month: 9, day: 27).label(locale: locale), "Sep 27, 1990")
        XCTAssertEqual(PartialDate(year: nil, month: 9, day: 27).label(locale: locale), "Sep 27")
        XCTAssertEqual(PartialDate(year: 1990, month: 9, day: nil).label(locale: locale), "September 1990")
        XCTAssertEqual(PartialDate(year: nil, month: 2, day: nil).label(locale: locale), "February")
        XCTAssertEqual(PartialDate(year: 1990, month: nil, day: nil).label(locale: locale), "1990")
        XCTAssertEqual(PartialDate(year: 1990, month: nil, day: 12).label(locale: locale), "1990")
        XCTAssertEqual(PartialDate(year: nil, month: 2, day: 29).label(locale: locale), "Feb 29")
        XCTAssertEqual(PartialDate(year: nil, month: 2, day: 31).label(locale: locale), "February")
        XCTAssertNil(PartialDate(year: nil, month: nil, day: 12).label(locale: locale))
        XCTAssertNil(PartialDate(year: nil, month: 13, day: 1).label(locale: locale))
    }

    func testProfileFacts() throws {
        let staff = try JSONDecoder().decode(PersonProfile.Profile.self, from: Data("""
        {"description":"__Height:__ 157 cm\\n__Hometown:__ Duplicate","favourites":1200,"age":36,"gender":"Female",
         "bloodType":"A","homeTown":"Oita Prefecture, Japan","yearsActive":[2008],"primaryOccupations":["Voice Actor","Vocalist"],
         "dateOfBirth":{"year":1990,"month":9,"day":27},"dateOfDeath":{"year":null,"month":null,"day":null},
         "staffMedia":{"pageInfo":{"hasNextPage":true,"total":140},"edges":[
           {"staffRole":"Theme Song Performance (OP)","node":{"id":1,"title":{"romaji":"A"},"coverImage":{},"genres":[],"synonyms":[],"format":"TV"}},
           {"staffRole":"Theme Song Performance (ED)","node":{"id":1,"title":{"romaji":"A"},"coverImage":{},"genres":[],"synonyms":[],"format":"TV"}},
           {"staffRole":"Original Story","node":{"id":2,"title":{"romaji":"B"},"coverImage":{},"genres":[],"synonyms":[],"format":"MANGA"}}]}}
        """.utf8))
        let bio = Biography(staff.description)
        let facts = staff.facts(character: false, biography: bio)
        XCTAssertEqual(facts.map(\.label), ["Occupation", "Gender", "Age", "Birthday", "Years active", "Hometown", "Blood type", "Height", "Favourites"])
        XCTAssertEqual(facts.first?.value, "Voice Actor, Vocalist")
        XCTAssertEqual(facts.first { $0.label == "Years active" }?.value, "2008–present")
        XCTAssertEqual(facts.first { $0.label == "Hometown" }?.value, "Oita Prefecture, Japan")
        XCTAssertFalse(facts.contains { $0.label == "Died" })
        XCTAssertEqual(staff.credits.map(\.id), [1, 2])
        XCTAssertEqual(staff.credits.first?.roles.count, 2)
        XCTAssertEqual(staff.credits.last?.subtitle, "Manga · Original Story")
        XCTAssertTrue(staff.hasMore)
        XCTAssertTrue(staff.moreCredits)

        let character = try JSONDecoder().decode(PersonProfile.Profile.self, from: Data("""
        {"description":null,"favourites":0,"age":"1000+","gender":"Female","bloodType":null,
         "name":{"alternative":["Frieren the Slayer",""]},"dateOfBirth":{"year":null,"month":null,"day":null}}
        """.utf8))
        XCTAssertEqual(character.facts(character: true, biography: Biography(nil)).map(\.value), ["Female", "1000+", "Frieren the Slayer"])

        XCTAssertEqual(PersonProfile.Profile.yearsActive([2001, 2015]), "2001–2015")
        XCTAssertEqual(PersonProfile.Profile.yearsActive([1980], ended: 2019), "1980–2019")
        XCTAssertNil(PersonProfile.Profile.yearsActive([]))
        XCTAssertEqual(PersonProfile.Profile.roleLabel("MAIN"), "Main")
        XCTAssertEqual(PersonProfile.Profile.roleLabel("Director"), "Director")
    }

    func testProfileIdentityIncludesKind() throws {
        let decode = { (json: String) in try JSONDecoder().decode(Person.self, from: Data(json.utf8)) }
        var character = try decode(#"{"id":5,"name":{"full":"A"}}"#)
        character.character = true
        let staff = try decode(#"{"id":5,"name":{"full":"A"}}"#)
        XCTAssertNotEqual(PersonProfile.Key(character), PersonProfile.Key(staff))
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
        let isolatedHomeCache = FileManager.default.temporaryDirectory
            .appendingPathComponent("saizen-layout-home-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: isolatedHomeCache) }
        let library = Library(homeCacheURL: isolatedHomeCache)
        let sample = [try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":42,"title":{"romaji":"Sample"},"coverImage":{},"genres":["Adventure"],"synonyms":[],"episodes":12}
        """.utf8))]
        library.trending = sample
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
            try await Task.sleep(for: .milliseconds(500))
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(view.bounds.size, size, name)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertTrue(rendered.insert(data).inserted, "Repeated image for \(name)")
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            attachment.name = "\(name)-\(Int(size.width))x\(Int(size.height)).png"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        for size in [NSSize(width: 720, height: 540), NSSize(width: 1180, height: 800), NSSize(width: 1180, height: 2000)] {
            window.setContentSize(size)
            library.trending = sample
            library.navigate(.settings)
            for pane in [Preferences.Pane.appearance, .sync, .playback] {
                library.preferencesPane = pane
                try await capture(pane.rawValue, size: size)
            }
            for section in [Section.home, .search, .schedule, .modules, .downloads] {
                library.navigate(section)
                try await capture(section.rawValue, size: size)
            }
            if ProcessInfo.processInfo.environment["SAIZEN_LIVE_CHECKS"] == "1" {
                library.navigate(.schedule)
                try await Task.sleep(for: .seconds(5))
                try await capture("Schedule live", size: size)
                library.trending = try await Catalog.fetch(.trending)
                library.navigate(.home)
                try await Task.sleep(for: .seconds(3))
                try await capture("Home live", size: size)
                let frieren = try await Catalog.byID(154587)
                library.detailTabs = [:]
                library.open(frieren)
                try await Task.sleep(for: .seconds(4))
                try await capture("Detail episodes", size: size)
                for (index, tab) in ["Detail about", "Detail relations"].enumerated() {
                    let picker = try XCTUnwrap(findTabPicker(in: view))
                    picker.selectedSegment = index + 1
                    picker.sendAction(picker.action, to: picker.target)
                    try await Task.sleep(for: .seconds(3))
                    try await capture(tab, size: size)
                }
                let info = try await TitleInfo.load(154587)
                let character = try XCTUnwrap(info.people("Characters").first { $0.id == 176754 })
                let actor = try XCTUnwrap(character.voices.first)
                XCTAssertEqual(actor.id, 112215)
                let director = try XCTUnwrap(info.people("Staff").first { $0.role.localizedCaseInsensitiveContains("Director") })
                library.openPerson(character)
                try await Task.sleep(for: .seconds(4))
                try await capture("Character", size: size)
                library.openPerson(actor)
                try await Task.sleep(for: .seconds(4))
                try await capture("Voice actor", size: size)
                library.back()
                XCTAssertEqual(library.person?.id, character.id)
                library.back()
                library.openPerson(director)
                try await Task.sleep(for: .seconds(4))
                try await capture("Staff", size: size)
                library.back()
                XCTAssertNil(library.person)
                XCTAssertEqual(library.detail?.id, 154587)
                library.open(try XCTUnwrap(info.watchOrder(frieren).first { $0.id != frieren.id }))
                library.back()
                XCTAssertEqual(library.detail?.id, 154587)
                XCTAssertEqual(library.detailTabs[154587], .relations)
            }
        }
    }

    /// The title detail's Episodes, About and Relations control, found in the AppKit view tree.
    @MainActor
    private func findTabPicker(in view: NSView) -> NSSegmentedControl? {
        if let control = view as? NSSegmentedControl, control.segmentCount == 3,
           control.label(forSegment: 1) == "About" { return control }
        for child in view.subviews { if let found = findTabPicker(in: child) { return found } }
        return nil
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

    func testAppearanceSliderGrooveHaptics() {
        var haptics = SliderGrooveHaptics(step: 1, minInterval: 0.015)
        haptics.sync(to: 41)

        // Programmatic updates (Preset click / Reset appearance) must not fire haptics.
        XCTAssertNil(haptics.pattern(for: 200, in: 0...360, isEditing: false, now: 1.0))

        // Scrubbing across discrete grooves emits alignment ticks.
        XCTAssertEqual(haptics.pattern(for: 201, in: 0...360, isEditing: true, now: 1.02), .alignment)
        // Same groove does not re-fire.
        XCTAssertNil(haptics.pattern(for: 201, in: 0...360, isEditing: true, now: 1.05))
        // Rapid drag within minInterval is throttled for interior ticks.
        XCTAssertNil(haptics.pattern(for: 202, in: 0...360, isEditing: true, now: 1.025))
        XCTAssertEqual(haptics.pattern(for: 203, in: 0...360, isEditing: true, now: 1.04), .alignment)

        // Endpoints always fire firmer levelChange detent even immediately after a tick.
        XCTAssertEqual(haptics.pattern(for: 360, in: 0...360, isEditing: true, now: 1.041), .levelChange)
        XCTAssertEqual(haptics.pattern(for: 0, in: 0...100, isEditing: true, now: 1.042), .levelChange)
    }
}
