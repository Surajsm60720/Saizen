import XCTest
@testable import Saizen

final class HistoryTests: XCTestCase {
    @MainActor
    func testResumeAndAdvance() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":1,"title":{"romaji":"Test"},"coverImage":{},"genres":[],"synonyms":[],"episodes":2}
        """.utf8))
        let history = History(defaults: defaults)
        history.record(Checkpoint(anime: anime, episode: 1, position: 510, duration: 1400))
        XCTAssertEqual(History(defaults: defaults).checkpoint(for: anime)?.position, 510)
        history.record(Checkpoint(anime: anime, episode: 1, position: 1260, duration: 1400))
        XCTAssertEqual(History(defaults: defaults).checkpoint(for: anime)?.episode, 2)
        history.record(Checkpoint(anime: anime, episode: 2, position: 1400, duration: 1400))
        XCTAssertNil(History(defaults: defaults).checkpoint(for: anime))
        history.record(Checkpoint(anime: anime, episode: 2, position: 8, duration: 1400), replay: true)
        XCTAssertEqual(History(defaults: defaults).checkpoint(for: anime)?.position, 8)
    }

    @MainActor
    func testSyncWhilePreviousExchangeIsRunning() async throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":42,"title":{"romaji":"Sample"},"coverImage":{},"genres":[],"synonyms":[],"episodes":12}
        """.utf8))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: file) }
        let history = History(defaults: defaults, connected: true) { try WatchSync.merge($0, file: file) }
        history.record(Checkpoint(anime: anime, episode: 4, position: 702, duration: 1400))
        history.sync()
        history.record(Checkpoint(anime: anime, episode: 4, position: 510, duration: 1400))
        history.sync()
        let deadline = Date().addingTimeInterval(5)
        while history.syncing && Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(history.syncing)
        XCTAssertEqual(try WatchSync.merge([], file: file).first?.positionSec, 510)
        history.remove(anime.id)
        while history.syncing && Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(try WatchSync.merge([], file: file).first?.deleted, true)
    }
}
