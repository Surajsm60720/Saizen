import XCTest
@testable import Saizen

final class WatchSyncTests: XCTestCase {
    private func point(time: Int64, position: Double, completed: Bool = false, deleted: Bool = false) -> WatchPoint {
        WatchPoint(anilistId: 42, episode: 4, positionSec: position, durationSec: 1400, completed: completed,
                   updatedAt: time, totalEpisodes: 12, idMal: 78, title: "Sample", cover: nil, deleted: deleted)
    }

    func testTwoDevicesAndBackwardSeek() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("history.json")
        let phone = point(time: 100, position: 702)
        let mac = point(time: 200, position: 510)
        XCTAssertEqual(try WatchSync.merge([phone], file: file), [phone])
        XCTAssertEqual(try WatchSync.merge([mac], file: file), [mac])
        XCTAssertEqual(try WatchSync.merge([phone], file: file), [mac])
        let removed = point(time: 300, position: 510, deleted: true)
        XCTAssertEqual(try WatchSync.merge([removed], file: file), [removed])
        XCTAssertEqual(try WatchSync.merge([mac], file: file), [removed])
    }

    func testInvalidFileIsPreserved() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let data = Data(#"{"version":2,"entries":[]}"#.utf8)
        try data.write(to: file)
        XCTAssertThrowsError(try WatchSync.merge([point(time: 10, position: 5)], file: file))
        XCTAssertEqual(try Data(contentsOf: file), data)
    }

    func testQualitySelection() throws {
        let url = try XCTUnwrap(URL(string: "https://example.org/test.mp4"))
        let streams = ["480p", "1080p", "2160p"].map { StreamCandidate(url: url, quality: $0, moduleId: "fixture", kind: .mp4) }
        XCTAssertEqual(StreamCandidate.preferred(streams, quality: "720p")?.quality, "480p")
        XCTAssertEqual(StreamCandidate.preferred(streams, quality: "1080p")?.quality, "1080p")
        XCTAssertEqual(StreamCandidate.preferred(streams, quality: "2160p", lowData: true)?.quality, "480p")
    }

    func testCleanupPreservesVideosInSelectedFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let movie = folder.appendingPathComponent("personal.mp4")
        let bytes = Data([1, 2, 3])
        try bytes.write(to: movie)
        DownloadCoordinator.purgeOrphanLibraryFiles(in: folder, referenced: [], customFolder: true)
        XCTAssertEqual(try Data(contentsOf: movie), bytes)
    }

    @MainActor
    func testPrivateProgressDoesNotPersist() throws {
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":1,"title":{"romaji":"Example"},"coverImage":{},"genres":[],"synonyms":[],"episodes":2}
        """.utf8))
        let session = History(defaults: nil)
        session.record(Checkpoint(anime: anime, episode: 1, position: 104, duration: 1200))
        XCTAssertEqual(session.checkpoint(for: anime)?.position, 104)
        session.clear()
        XCTAssertNil(session.checkpoint(for: anime))
    }
}
