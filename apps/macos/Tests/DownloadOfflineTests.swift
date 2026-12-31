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
        let reloadedTracks = OfflineDownloadMeta.loadSubtitles(jobId: "job-1", baseDir: dir)
        XCTAssertEqual(reloadedTracks.count, 1)
        XCTAssertTrue(reloadedTracks[0].url.isFileURL)
        let text = try String(contentsOf: reloadedTracks[0].url, encoding: .utf8)
        let cues = SaizenCaptionPolicy.parseWebVTT(text)
        XCTAssertEqual(cues.count, 1)
        XCTAssertEqual(cues[0].text, "Beyond Journey's End")

        OfflineDownloadMeta.removeSubtitles(jobId: "job-1", baseDir: dir)
        XCTAssertTrue(OfflineDownloadMeta.loadSubtitles(jobId: "job-1", baseDir: dir).isEmpty)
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
}
