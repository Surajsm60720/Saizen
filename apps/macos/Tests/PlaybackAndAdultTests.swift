import XCTest
@testable import Saizen

@MainActor
final class PlaybackAndAdultTests: XCTestCase {
    func testSubtitlePreferenceMatchingPerSource() {
        let en = SidecarSubtitle(url: URL(string: "https://example.com/en.vtt")!, label: "English")
        let es = SidecarSubtitle(url: URL(string: "https://example.com/es.vtt")!, label: "Spanish")

        XCTAssertEqual(
            Playback.matchSubtitlePreference("off", sidecars: [en, es], embeddedLabels: ["English"]),
            .off
        )
        XCTAssertEqual(
            Playback.matchSubtitlePreference("sidecar:spanish", sidecars: [en, es], embeddedLabels: ["English"]),
            .sidecar(es)
        )
        XCTAssertEqual(
            Playback.matchSubtitlePreference("embedded:English", sidecars: [en, es], embeddedLabels: ["Japanese", "English"]),
            .embedded(1)
        )
        XCTAssertEqual(
            Playback.matchSubtitlePreference("sidecar:French", sidecars: [en, es], embeddedLabels: ["English"]),
            .none
        )
    }

    func testAdultMultiTagIntersectionPreservesSafetyFilter() throws {
        let a = try XCTUnwrap(AdultBrowser.Title(["url": "https://example.com/a", "title": "Title A"]))
        let b = try XCTUnwrap(AdultBrowser.Title(["url": "https://example.com/b", "title": "Title B"]))
        let c = try XCTUnwrap(AdultBrowser.Title(["url": "https://example.com/c", "title": "Title C"]))
        // Minor-content filter still blocks restricted titles
        XCTAssertNil(AdultBrowser.Title(["url": "https://example.com/x", "title": "loli test"]))

        let combined = AdultBrowser.combineTagResults([[a, b], [b, c]])
        XCTAssertEqual(combined.map(\.id), [b.id])

        let single = AdultBrowser.combineTagResults([[a, c]])
        XCTAssertEqual(single.map(\.id), [a.id, c.id])
    }
}
