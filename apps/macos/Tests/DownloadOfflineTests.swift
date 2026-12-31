import XCTest
@testable import Saizen

@MainActor
final class DownloadOfflineTests: XCTestCase {
    private func record(id: String, episode: Int, season: String, status: String = "completed", speed: Int64 = 0) -> SaizenDownloadRecord {
        SaizenDownloadRecord(
            id: id,
            mediaId: 154587,
            episode: episode,
            seriesTitle: "Frieren",
            episodeTitle: "Episode \(episode)",
            poster: nil,
            resolution: "1080p",
            sourceLabel: "Fixture",
            seasonLabel: season,
            source: "https://example.com/ep\(episode).mp4",
            kind: "http",
            status: status,
            progress: status == "completed" ? 1 : 0.4,
            size: 1000,
            downloaded: status == "completed" ? 1000 : 400,
            speed: speed,
            error: nil,
            hash: id,
            name: "Frieren Ep \(episode)",
            relativePath: nil,
            managedAssetPath: nil,
            date: 1_700_000_000,
            files: 1,
            isIncognito: false,
            isAdult: false,
            autoSave: false,
            headers: nil
        )
    }

    func testSavedEpisodesGroupBySeasonAndSortEpisodes() {
        let jobs = [
            record(id: "s2e2", episode: 2, season: "Season 2"),
            record(id: "s1e3", episode: 3, season: "Season 1"),
            record(id: "s2e1", episode: 1, season: "Season 2"),
            record(id: "s1e1", episode: 1, season: "Season 1")
        ]
        let grouped = DownloadBrowser.groupedBySeason(jobs)
        XCTAssertEqual(grouped.map(\.season), ["Season 1", "Season 2"])
        XCTAssertEqual(grouped[0].jobs.map(\.episode), [1, 3])
        XCTAssertEqual(grouped[1].jobs.map(\.episode), [1, 2])
    }

    func testOfflineTitleAndSubtitlesRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let anime = Anime(
            id: 154587, idMal: 52991, isAdult: false,
            title: .init(english: "Frieren", romaji: "Sousou no Frieren", native: nil),
            coverImage: .init(large: nil, extraLarge: nil),
            bannerImage: nil, format: "TV", seasonYear: 2023, season: "FALL",
            status: "FINISHED", averageScore: 91, episodes: 28,
            genres: ["Adventure", "Fantasy"], synonyms: [],
            nextAiringEpisode: nil, description: "After a ten-year journey."
        )
        OfflineDownloadMeta.saveTitle(anime, baseDir: dir)
        let loaded = OfflineDownloadMeta.loadTitle(id: 154587, baseDir: dir)
        XCTAssertEqual(loaded?.id, 154587)
        XCTAssertEqual(loaded?.description, "After a ten-year journey.")
        XCTAssertEqual(OfflineDownloadMeta.seasonLabel(for: anime), "Fall 2023")

        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:04.000
        Beyond Journey's End
        """
        let savedTracks = OfflineDownloadMeta.saveSubtitleFiles(
            jobId: "job-1",
            tracks: [("English", Data(vtt.utf8))],
            baseDir: dir
        )
        XCTAssertEqual(savedTracks.count, 1)
        let reloadedTracks = OfflineDownloadMeta.loadSubtitles(jobId: "job-1", baseDir: dir, legacyBaseDir: nil)
        XCTAssertEqual(reloadedTracks.count, 1)
        XCTAssertTrue(reloadedTracks[0].url.isFileURL)
        let text = try String(contentsOf: reloadedTracks[0].url, encoding: .utf8)
        let cues = SaizenCaptionPolicy.parseWebVTT(text)
        XCTAssertEqual(cues.count, 1)
        XCTAssertEqual(cues[0].text, "Beyond Journey's End")

        OfflineDownloadMeta.removeSubtitles(jobId: "job-1", baseDir: dir, legacyBaseDir: nil)
        XCTAssertTrue(OfflineDownloadMeta.loadSubtitles(jobId: "job-1", baseDir: dir, legacyBaseDir: nil).isEmpty)

        // Lasting storage must live under Application Support (not Caches) and migrate legacy Caches files
        XCTAssertTrue(OfflineDownloadMeta.lastingBaseDir.path.contains("Application Support"))
        XCTAssertFalse(OfflineDownloadMeta.lastingBaseDir.path.contains("/Caches/"))
        let legacyDir = dir.appendingPathComponent("legacy-caches", isDirectory: true)
        let lastingDir = dir.appendingPathComponent("app-support", isDirectory: true)
        _ = OfflineDownloadMeta.saveSubtitleFiles(jobId: "legacy-job", tracks: [("English", Data(vtt.utf8))], baseDir: legacyDir)
        let migrated = OfflineDownloadMeta.loadSubtitles(jobId: "legacy-job", baseDir: lastingDir, legacyBaseDir: legacyDir)
        XCTAssertEqual(migrated.count, 1)
        XCTAssertTrue(migrated[0].url.path.hasPrefix(lastingDir.path), "Legacy subtitles should migrate to lasting storage")
        OfflineDownloadMeta.removeSubtitles(jobId: "legacy-job", baseDir: lastingDir, legacyBaseDir: legacyDir)
        XCTAssertTrue(OfflineDownloadMeta.loadSubtitles(jobId: "legacy-job", baseDir: lastingDir, legacyBaseDir: legacyDir).isEmpty)
    }

    func testQueueManifestSurvivesQuitAndReopen() throws {
        struct ManifestPayload: Codable {
            let settings: SaizenDownloadSettings
            let jobs: [SaizenDownloadRecord]
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let manifestURL = dir.appendingPathComponent("manifest.json")

        let payload = ManifestPayload(
            settings: .default,
            jobs: [
                record(id: "dl-1", episode: 1, season: "Season 1", status: "downloading", speed: 512_000),
                record(id: "dl-2", episode: 2, season: "Season 1", status: "paused", speed: 0),
                record(id: "dl-3", episode: 3, season: "Season 1", status: "completed", speed: 0)
            ]
        )
        let data = try JSONEncoder().encode(payload)
        try data.write(to: manifestURL, options: .atomic)

        let restored = try XCTUnwrap(DownloadCoordinator.decodeRestoredJobs(from: manifestURL))
        XCTAssertEqual(restored.count, 3)
        XCTAssertEqual(restored[0].status, "queued")
        XCTAssertEqual(restored[0].speed, 0)
        XCTAssertEqual(restored[1].status, "paused")
        XCTAssertEqual(restored[2].status, "completed")
    }

    func testRealDownloadQuitReopenStep1Start() async throws {
        XCTAssertNotEqual(Bundle.main.bundleIdentifier, "app.saizen.mac", "Never touch real downloads")
        let value = ProcessInfo.processInfo.environment["SAIZEN_TEST_PORT"] ?? ""
        try XCTSkipIf(value.isEmpty, "No loopback fixture configured")
        let port = try XCTUnwrap(UInt16(value))
        let queue = DownloadCoordinator.shared
        queue.updateSettings(["wifiOnly": false])
        for job in queue.records() where job.mediaId == 987659 {
            if job.status == "completed" { queue.deleteLibrary(ids: [job.id]) } else { queue.cancel(id: job.id) }
        }
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("saizen-quit-reopen.pid")
        try String(ProcessInfo.processInfo.processIdentifier).write(to: marker, atomically: true, encoding: .utf8)
        let id = try queue.enqueue(options: [
            "source": "http://127.0.0.1:\(port)/pause-long",
            "seriesTitle": "Quit Reopen Fixture",
            "mediaId": 987659,
            "episode": 1,
            "kind": "http"
        ])
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if let job = queue.records().first(where: { $0.id == id }),
               job.status == "downloading", job.downloaded > 0 {
                return
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Download never entered active downloading state")
    }

    func testRealDownloadQuitReopenStep2Resume() async throws {
        XCTAssertNotEqual(Bundle.main.bundleIdentifier, "app.saizen.mac", "Never touch real downloads")
        let value = ProcessInfo.processInfo.environment["SAIZEN_TEST_PORT"] ?? ""
        try XCTSkipIf(value.isEmpty, "No loopback fixture configured")
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("saizen-quit-reopen.pid")
        let prevPID = (try? String(contentsOf: marker, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        try XCTSkipIf(prevPID == nil, "Run Step1Start in a prior process first")
        defer { try? FileManager.default.removeItem(at: marker) }
        let queue = DownloadCoordinator.shared
        let initial = try XCTUnwrap(queue.records().first(where: { $0.mediaId == 987659 }),
                                    "Expected in-flight job to survive quit and reopen")
        if prevPID != String(ProcessInfo.processInfo.processIdentifier) {
            XCTAssertNotEqual(initial.status, "completed", "Job must be restored in-flight after reopen, not already completed")
        }
        defer {
            if let current = queue.records().first(where: { $0.id == initial.id }) {
                if current.status == "completed" { queue.deleteLibrary(ids: [current.id]) } else { queue.cancel(id: current.id) }
            }
        }
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            if let job = queue.records().first(where: { $0.id == initial.id }), job.status == "completed" {
                let sample = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "sample-test", withExtension: "mp4"))
                var file: URL?
                try queue.playLibraryItem(id: job.id) { url, _, _ in file = url }
                XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(file)), try Data(contentsOf: sample))
                return
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("Restored download did not complete after reopen")
    }
}
