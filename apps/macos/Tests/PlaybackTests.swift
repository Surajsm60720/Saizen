import AVFoundation
import XCTest
@testable import Saizen

final class PlaybackTests: XCTestCase {
    func testOnlyDirectVideoSources() throws {
        let urls = ["magnet:?xt=urn:btih:sample", "https://example.org/video.torrent", "http://example.org/video.mp4"]
        let streams = try urls.map { StreamCandidate(url: try XCTUnwrap(URL(string: $0)), moduleId: "sample", kind: .other) }
        XCTAssertNil(StreamCandidate.preferred(streams, quality: "1080p"))
        let direct = StreamCandidate(url: try XCTUnwrap(URL(string: "https://example.org/stream?key=sample")),
                                     moduleId: "sample", kind: .other)
        XCTAssertTrue(direct.isDirectVideo)
    }
    @MainActor
    func testLocalPlaybackResumeAndStop() async throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":10,"title":{"romaji":"Sample"},"coverImage":{},"genres":[],"synonyms":[],"episodes":2}
        """.utf8))
        let history = History(defaults: defaults)
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "sample-test", withExtension: "mp4"))
        let source = StreamCandidate(url: url, moduleId: "sample", kind: .mp4)
        let first = Playback(anime: anime, episode: 1, history: history)
        defer { first.stop() }
        first.player.isMuted = true
        first.play(source)
        try await waitUntil { first.player.currentTime().seconds > 0.5 }
        first.player.pause()
        first.stop()
        XCTAssertNil(first.player.currentItem)
        let saved = try XCTUnwrap(History(defaults: defaults).checkpoint(for: anime))
        XCTAssertGreaterThan(saved.position, 0.5)
        let second = Playback(anime: anime, episode: 1, history: History(defaults: defaults))
        defer { second.stop() }
        second.player.isMuted = true
        second.play(source)
        try await waitUntil { second.player.currentTime().seconds >= saved.position }
        XCTAssertEqual(second.player.currentTime().seconds, saved.position, accuracy: 0.5)
    }

    @MainActor
    func testStallRecoveryLeavesSlowStreamAloneKeepsPausedAndSwitchesDeadStream() async throws {
        let value = ProcessInfo.processInfo.environment["SAIZEN_TEST_PORT"] ?? ""
        try XCTSkipIf(value.isEmpty, "No loopback fixture configured")
        let port = try XCTUnwrap(UInt16(value))
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":42,"title":{"romaji":"Stall Test"},"coverImage":{},"genres":[],"synonyms":[],"episodes":1}
        """.utf8))

        let slowSource = StreamCandidate(url: URL(string: "http://127.0.0.1:\(port)/slow-stream")!, moduleId: "slow-mod", kind: .mp4)
        let backupSource = StreamCandidate(url: URL(string: "http://127.0.0.1:\(port)/healthy-stream")!, moduleId: "backup-mod", kind: .mp4)
        let deadSource = StreamCandidate(url: URL(string: "http://127.0.0.1:\(port)/dead-stream")!, moduleId: "dead-mod", kind: .mp4)

        // 1. Slow stream that is still loading is left alone and never jumps backward
        let slowPlayback = Playback(anime: anime, episode: 1, history: History(defaults: nil))
        defer { slowPlayback.stop() }
        slowPlayback.stallCheckInterval = .milliseconds(400)
        slowPlayback.maxStalledChecks = 2
        slowPlayback.player.isMuted = true
        slowPlayback.play(slowSource, alternatives: [slowSource, backupSource])

        try await waitUntil(timeout: 8) { slowPlayback.player.currentTime().seconds > 0.4 }
        let t1 = slowPlayback.player.currentTime().seconds
        try await Task.sleep(for: .milliseconds(900))
        let t2 = slowPlayback.player.currentTime().seconds
        XCTAssertEqual(slowPlayback.current?.moduleId, "slow-mod", "Slow stream still loading must not be dropped")
        XCTAssertTrue(slowPlayback.failedSources.isEmpty)
        XCTAssertGreaterThanOrEqual(t2, t1 - 0.1, "Playback must not jump backward")

        // 2. Paused video stays paused even if a stall notification fires
        slowPlayback.togglePlay()
        XCTAssertEqual(slowPlayback.player.timeControlStatus, .paused)
        if let item = slowPlayback.player.currentItem {
            NotificationCenter.default.post(name: AVPlayerItem.playbackStalledNotification, object: item)
        }
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(slowPlayback.player.timeControlStatus, .paused, "Paused video must stay paused")
        slowPlayback.stop()

        // 3. Dead stream (stops sending bytes mid-playback) moves to backup source at the same position
        let deadPlayback = Playback(anime: anime, episode: 1, history: History(defaults: nil))
        defer { deadPlayback.stop() }
        deadPlayback.stallCheckInterval = .milliseconds(400)
        deadPlayback.maxStalledChecks = 2
        deadPlayback.player.isMuted = true
        deadPlayback.play(deadSource, alternatives: [deadSource, backupSource])

        try await waitUntil(timeout: 8) { deadPlayback.loaded && deadPlayback.player.currentTime().seconds > 0.2 }
        try await waitUntil(timeout: 12) { deadPlayback.current?.moduleId == "backup-mod" }
        XCTAssertTrue(deadPlayback.failedSources.contains(deadSource))
        try await waitUntil(timeout: 8) { deadPlayback.loaded && deadPlayback.player.currentTime().seconds > 0.2 }
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 8, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { throw URLError(.timedOut) }
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    @MainActor
    func testDownloadQueueAndOfflinePlayback() async throws {
        XCTAssertNotEqual(Bundle.main.bundleIdentifier, "app.saizen.mac", "Never touch real downloads")
        let value = ProcessInfo.processInfo.environment["SAIZEN_TEST_PORT"] ?? ""
        try XCTSkipIf(value.isEmpty, "No loopback fixture configured")
        let port = try XCTUnwrap(UInt16(value))
        XCTAssertGreaterThan(port, 0)
        let queue = DownloadCoordinator.shared
        let original = queue.currentSettings().wifiOnly
        queue.updateSettings(["wifiOnly": false])
        defer { queue.updateSettings(["wifiOnly": original]) }
        let options: [String: Any] = [
            "source": "http://127.0.0.1:\(port)/pause", "seriesTitle": "Queue fixture",
            "mediaId": 987654, "episode": 1, "kind": "http"
        ]
        let id = try queue.enqueue(options: options)
        defer {
            if queue.records().first(where: { $0.id == id })?.status == "completed" {
                queue.deleteLibrary(ids: [id])
            } else {
                queue.cancel(id: id)
            }
        }
        func record() -> SaizenDownloadRecord? { queue.records().first { $0.id == id } }
        XCTAssertThrowsError(try queue.enqueue(options: options))
        try await waitUntil(timeout: 30) { (record()?.downloaded ?? 0) > 0 }
        XCTAssertEqual(record()?.status, "downloading")
        queue.pause(id: id)
        XCTAssertEqual(record()?.status, "paused")
        try await Task.sleep(for: .milliseconds(100))
        queue.resume(id: id)
        try await waitUntil(timeout: 30) { ["completed", "failed"].contains(record()?.status ?? "") }
        let job = try XCTUnwrap(record())
        XCTAssertEqual(job.status, "completed", job.error ?? "")
        queue.clearCache()
        let sample = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "sample-test", withExtension: "mp4"))
        var file: URL?
        try queue.playLibraryItem(id: id) { url, _, _ in file = url }
        let saved = try XCTUnwrap(file)
        XCTAssertTrue(saved.isFileURL)
        XCTAssertEqual(try Data(contentsOf: saved), try Data(contentsOf: sample))
        let session = Playback(anime: Anime.saved(job), episode: 1, history: History(defaults: nil))
        defer { session.stop() }
        session.player.isMuted = true
        session.play(StreamCandidate(url: saved, moduleId: "Saved", kind: .mp4))
        try await waitUntil { session.player.currentTime().seconds > 0.5 }
    }

    /// Saves a real HLS stream and plays it from disk.
    @MainActor
    func testStreamedEpisodePlaysOffline() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SAIZEN_LIVE_CHECKS"] == "1")
        XCTAssertNotEqual(Bundle.main.bundleIdentifier, "app.saizen.mac", "Never touch real downloads")
        let source = try XCTUnwrap(URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/bipbop_4x3_variant.m3u8"))
        let probe = await StreamProbe.check(StreamCandidate(url: source, moduleId: "sample", kind: .hls))
        XCTAssertEqual(probe?.hls, true)
        let queue = DownloadCoordinator.shared
        let original = queue.currentSettings()
        queue.updateSettings(["wifiOnly": false, "preferredQuality": "480p"])
        defer { queue.updateSettings(["wifiOnly": original.wifiOnly, "preferredQuality": original.preferredQuality]) }
        let id = try queue.enqueue(options: ["source": source.absoluteString, "seriesTitle": "Stream fixture",
                                             "mediaId": 987655, "episode": 1, "kind": "hls"])
        func record() -> SaizenDownloadRecord? { queue.records().first { $0.id == id } }
        defer { if record()?.status == "completed" { queue.deleteLibrary(ids: [id]) } else { queue.cancel(id: id) } }
        try await waitUntil(timeout: 400) { ["completed", "failed"].contains(record()?.status ?? "") }
        let job = try XCTUnwrap(record())
        XCTAssertEqual(job.status, "completed", job.error ?? "")
        var file: URL?
        try queue.playLibraryItem(id: id) { url, _, _ in file = url }
        let saved = try XCTUnwrap(file)
        XCTAssertTrue(saved.isFileURL)
        XCTAssertEqual(AVURLAsset(url: saved).assetCache?.isPlayableOffline, true)
        let session = Playback(anime: Anime.saved(job), episode: 1, history: History(defaults: nil))
        defer { session.stop() }
        session.player.isMuted = true
        session.play(StreamCandidate(url: saved, moduleId: "Saved", kind: .hls))
        try await waitUntil(timeout: 20) { session.player.currentTime().seconds > 0.5 }
        XCTAssertFalse(session.player.currentItem?.accessLog()?.events.contains { $0.numberOfBytesTransferred > 0 } ?? false,
                       "A saved episode must not use the network")
    }

    func testSidecarTiming() throws {
        let cues = SaizenCaptionPolicy.parseWebVTT("WEBVTT\n\n00:01.250 --> 00:03.500\n<i>First line</i>\nSecond line")
        let cue = try XCTUnwrap(cues.first)
        XCTAssertEqual(cue.start, 1.25)
        XCTAssertEqual(cue.end, 3.5)
        XCTAssertEqual(cue.text, "First line\nSecond line")
    }

    @MainActor
    func testFailedSourceAndSwitchPreservePosition() async throws {
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":42,"title":{"romaji":"Sample"},"coverImage":{},"genres":[],"synonyms":[],"episodes":12}
        """.utf8))
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "sample-test", withExtension: "mp4"))
        let broken = StreamCandidate(url: url.appendingPathExtension("missing"), moduleId: "broken", kind: .mp4)
        let first = StreamCandidate(url: url, moduleId: "first", kind: .mp4)
        let second = StreamCandidate(url: url, moduleId: "second", kind: .mp4)
        let session = Playback(anime: anime, episode: 1, history: History(defaults: nil))
        defer { session.stop() }
        session.player.isMuted = true
        session.play(broken, alternatives: [broken, first, second])
        try await waitUntil { session.current == first && session.player.currentTime().seconds > 0.6 }
        session.player.pause()
        let position = session.player.currentTime().seconds
        session.play(second)
        try await waitUntil { session.player.currentTime().seconds >= position }
        XCTAssertEqual(session.player.currentTime().seconds, position, accuracy: 0.5)
        XCTAssertNil(session.error)
    }
}

extension PlaybackTests {
    @MainActor
    func testCancelledLookupDoesNotStartPlayback() async throws {
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":12,"title":{"romaji":"Sample"},"coverImage":{},"genres":[],"synonyms":[],"episodes":1}
        """.utf8))
        let session = Playback(anime: anime, episode: 1, history: History(defaults: nil))
        session.start()
        session.stop()
        await Task.yield()
        XCTAssertNil(session.player.currentItem)
        XCTAssertNil(session.error)
    }

    func testModuleContract() async throws {
        let module = try ModuleResolveSession(moduleId: "fixture", scriptSource: """
        function searchResults(query) { return [{ title: query, url: "https://example.org/title" }] }
        function extractEpisodes(url) { return [{ number: 1, url: url + "/1" }] }
        function extractStreamUrl(url) {
          return { streams: [{ url: url + ".m3u8", headers: { Referer: "https://example.org" } }] }
        }
        """, baseURL: nil)
        defer { module.teardown() }
        let matches = try await module.searchResults("Sample")
        let title = try XCTUnwrap(matches.first?["url"] as? String)
        let episodes = try await module.extractEpisodes(title)
        let url = try XCTUnwrap(episodes.first?["url"] as? String)
        let streams = try await module.extractStreamUrl(url)
        let stream = try XCTUnwrap(streams.first)
        XCTAssertEqual(stream.kind, .hls)
        XCTAssertEqual(stream.headers["Referer"], "https://example.org")
    }

    /// A backup or primary source on a frozen server never leaves AVPlayerItem.status == .unknown.
    /// Startup timeout must fail it over to the next candidate instead of hanging at 0:00.
    @MainActor
    func testUnresponsiveStartupTimesOutAndSwitchesToBackup() async throws {
        let port = try XCTUnwrap(ProcessInfo.processInfo.environment["SAIZEN_TEST_PORT"].flatMap(Int.init),
                                 "Start scripts/reliability/fixtures.py and set SAIZEN_TEST_PORT")
        let hungURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/frozen-startup"))
        let backupURL = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "sample-test", withExtension: "mp4"))
        let anime = try JSONDecoder().decode(Anime.self, from: Data("""
        {"id":43,"title":{"romaji":"Frozen Host"},"coverImage":{},"genres":[],"synonyms":[],"episodes":12}
        """.utf8))
        let hung = StreamCandidate(url: hungURL, moduleId: "frozen-mod", kind: .mp4)
        let backup = StreamCandidate(url: backupURL, moduleId: "backup-mod", kind: .mp4)
        let session = Playback(anime: anime, episode: 1, history: History(defaults: nil))
        defer { session.stop() }
        session.player.isMuted = true
        session.startupTimeout = .milliseconds(400)
        session.play(hung, alternatives: [hung, backup])
        do {
            try await waitUntil(timeout: 8) { session.current == backup && session.player.currentTime().seconds > 0.3 }
        } catch {
            XCTFail("Timed out: current=\(session.current?.moduleId ?? "nil") loaded=\(session.loaded) failed=\(session.failedSources.map(\.moduleId)) error=\(session.error ?? "nil") status=\(session.player.currentItem?.status.rawValue ?? -1) pos=\(session.player.currentTime().seconds)")
        }
        XCTAssertEqual(session.failedSources, [hung])
        XCTAssertNil(session.error)
    }
}
