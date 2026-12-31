import XCTest
@testable import Saizen

@MainActor
final class ModulesAndTrackersTests: XCTestCase {
    func testModuleHealthReasonLabelsAreClear() {
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: nil, height: 0, incomplete: false), "Not used yet")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "ready", height: 1080, incomplete: false), "Last check opened at 1080p")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "ready", height: 0, incomplete: false), "Last check opened a video")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "ready", height: 720, incomplete: true), "Last check opened at 720p (partial)")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "noMatch", height: 0, incomplete: false), "Last check couldn’t match the title on this source")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "missing", height: 0, incomplete: true), "Last check found the show, but not the episode")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "empty", height: 0, incomplete: false), "Last check returned no playable video link")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "unavailable", height: 0, incomplete: false), "Last check got a video link that failed to open")
        XCTAssertEqual(ModuleBrowser.healthReasonLabel(last: "error", height: 0, incomplete: false), "Last check failed to get a response — try again or update this source")

        for realOutcome in ["ready", "noMatch", "missing", "empty", "unavailable", "error"] {
            let label = ModuleBrowser.healthReasonLabel(last: realOutcome, height: 0, incomplete: false)
            XCTAssertFalse(label.contains(realOutcome), "Outcome \(realOutcome) leaked raw key into label: \(label)")
        }
    }

    func testTrackerConflictResolutionMergesConcurrentWebsiteEdits() {
        let base = ListEntry(status: .current, progress: 5, score: 7, rewatches: 0)
        // Website advanced progress to 8; user in Saizen updated score to 9
        let local = ListEntry(status: .current, progress: 5, score: 9, rewatches: 0)
        let remote = ListEntry(status: .current, progress: 8, score: 7, rewatches: 0)

        let resolved = Trackers.resolveConflict(base: base, local: local, remote: remote)
        XCTAssertTrue(resolved.conflict)
        XCTAssertEqual(resolved.merged, ListEntry(status: .current, progress: 8, score: 9, rewatches: 0))

        // Both advanced progress; higher progress wins
        let local2 = ListEntry(status: .current, progress: 6, score: 7, rewatches: 0)
        let remote2 = ListEntry(status: .current, progress: 9, score: 8, rewatches: 1)
        let resolved2 = Trackers.resolveConflict(base: base, local: local2, remote: remote2)
        XCTAssertTrue(resolved2.conflict)
        XCTAssertEqual(resolved2.merged, ListEntry(status: .current, progress: 9, score: 8, rewatches: 1))

        // No remote change -> apply local cleanly without conflict
        let resolved3 = Trackers.resolveConflict(base: base, local: local, remote: base)
        XCTAssertFalse(resolved3.conflict)
        XCTAssertEqual(resolved3.merged, local)
    }
}
