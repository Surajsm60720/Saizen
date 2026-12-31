import SwiftUI

enum OfflineDownloadMeta {
    struct StoredTrack: Codable, Equatable {
        let label: String
        let filename: String
    }

    static var defaultBaseDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Saizen", isDirectory: true)
    }

    /// Lasting app storage (Application Support) for downloaded sidecar subtitles so macOS Caches cleanup won't drop them.
    static var lastingBaseDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? defaultBaseDir
        return base.appendingPathComponent("Saizen", isDirectory: true)
    }

    static func saveTitle(_ anime: Anime, baseDir: URL = defaultBaseDir) {
        guard !anime.isRestricted, anime.id != 0 else { return }
        let dir = baseDir.appendingPathComponent("offline-titles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(anime.id).json")
        if let data = try? JSONEncoder().encode(anime) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func loadTitle(id: Int, baseDir: URL = defaultBaseDir) -> Anime? {
        let url = baseDir
            .appendingPathComponent("offline-titles", isDirectory: true)
            .appendingPathComponent("\(id).json")
        guard let data = try? Data(contentsOf: url),
              let anime = try? JSONDecoder().decode(Anime.self, from: data),
              !anime.isRestricted else { return nil }
        return anime
    }

    static func saveSubtitleFiles(
        jobId: String,
        tracks: [(label: String, data: Data)],
        baseDir: URL = lastingBaseDir
    ) -> [SidecarSubtitle] {
        guard !tracks.isEmpty else { return [] }
        let safeId = jobId.replacingOccurrences(of: "/", with: "_")
        let dir = baseDir
            .appendingPathComponent("offline-subtitles", isDirectory: true)
            .appendingPathComponent(safeId, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var stored: [StoredTrack] = []
        var out: [SidecarSubtitle] = []
        for (index, item) in tracks.enumerated() {
            let filename = "track-\(index).vtt"
            let fileURL = dir.appendingPathComponent(filename)
            if (try? item.data.write(to: fileURL, options: .atomic)) != nil {
                stored.append(StoredTrack(label: item.label, filename: filename))
                out.append(SidecarSubtitle(url: fileURL, label: item.label))
            }
        }
        if let manifestData = try? JSONEncoder().encode(stored) {
            try? manifestData.write(to: dir.appendingPathComponent("tracks.json"), options: .atomic)
        }
        return out
    }

    private static func readSubtitles(jobId: String, from baseDir: URL) -> [SidecarSubtitle] {
        let safeId = jobId.replacingOccurrences(of: "/", with: "_")
        let dir = baseDir
            .appendingPathComponent("offline-subtitles", isDirectory: true)
            .appendingPathComponent(safeId, isDirectory: true)
        let manifestURL = dir.appendingPathComponent("tracks.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let stored = try? JSONDecoder().decode([StoredTrack].self, from: data) else { return [] }
        return stored.compactMap { entry in
            let url = dir.appendingPathComponent(entry.filename)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return SidecarSubtitle(url: url, label: entry.label)
        }
    }

    static func loadSubtitles(
        jobId: String,
        baseDir: URL = lastingBaseDir,
        legacyBaseDir: URL? = defaultBaseDir
    ) -> [SidecarSubtitle] {
        let current = readSubtitles(jobId: jobId, from: baseDir)
        if !current.isEmpty { return current }
        guard let legacyBaseDir, legacyBaseDir != baseDir else { return [] }
        let legacy = readSubtitles(jobId: jobId, from: legacyBaseDir)
        guard !legacy.isEmpty else { return [] }
        // Migrate existing legacy Caches subtitles into lasting storage while keeping them readable.
        let payload = legacy.compactMap { track -> (label: String, data: Data)? in
            guard let data = try? Data(contentsOf: track.url) else { return nil }
            return (track.label, data)
        }
        let migrated = saveSubtitleFiles(jobId: jobId, tracks: payload, baseDir: baseDir)
        return migrated.isEmpty ? legacy : migrated
    }

    static func removeSubtitles(
        jobId: String,
        baseDir: URL = lastingBaseDir,
        legacyBaseDir: URL? = defaultBaseDir
    ) {
        let safeId = jobId.replacingOccurrences(of: "/", with: "_")
        for root in [baseDir, legacyBaseDir].compactMap({ $0 }) {
            let dir = root
                .appendingPathComponent("offline-subtitles", isDirectory: true)
                .appendingPathComponent(safeId, isDirectory: true)
            try? FileManager.default.removeItem(at: dir)
        }
    }

    static func seasonLabel(for anime: Anime) -> String {
        let title = anime.name
        if let range = title.range(of: #"Season\s+\d+"#, options: [.regularExpression, .caseInsensitive]) {
            let matched = String(title[range])
            return matched.prefix(1).uppercased() + matched.dropFirst().lowercased()
        }
        if let season = anime.season, !season.isEmpty, let year = anime.seasonYear {
            return "\(season.capitalized) \(year)"
        }
        if let year = anime.seasonYear {
            return String(year)
        }
        return "Season 1"
    }

    static func fetchAndSaveSubtitles(jobId: String, stream: StreamCandidate, baseDir: URL = lastingBaseDir) async {
        var tracks = stream.subtitleTracks
        if tracks.isEmpty, let url = stream.subtitle {
            tracks = [SidecarSubtitle(url: url, label: "Subtitles")]
        }
        guard !tracks.isEmpty else { return }
        var downloaded: [(label: String, data: Data)] = []
        for track in tracks.prefix(8) {
            guard track.url.scheme?.lowercased() == "https" else { continue }
            var request = URLRequest(url: track.url, timeoutInterval: 15)
            if track.url.host == stream.url.host {
                request.allHTTPHeaderFields = stream.headers
            }
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200,
               !data.isEmpty, data.count <= 4_000_000 {
                downloaded.append((label: track.label, data: data))
            }
        }
        if !downloaded.isEmpty {
            _ = saveSubtitleFiles(jobId: jobId, tracks: downloaded, baseDir: baseDir)
        }
    }
}

extension StreamCandidate {
    var isDirectVideo: Bool {
        url.scheme?.lowercased() == "https" && url.host != nil && !url.path.lowercased().hasSuffix(".torrent")
    }

    static func preferred(_ sources: [Self], quality: String, lowData: Bool = false) -> Self? {
        let sources = sources.filter(\.isDirectVideo)
        let height = { (source: Self) in StreamResolver.parseQuality(source.quality ?? source.title) }
        if lowData {
            return sources.first { $0.kind == .hls } ?? sources.min { height($0) < height($1) }
        }
        let desired = StreamResolver.parseQuality(quality)
        let known = sources.filter { height($0) > 0 }
        return known.filter { height($0) <= desired }.max { height($0) < height($1) }
            ?? known.min { height($0) < height($1) } ?? sources.first
    }
}

@MainActor
@Observable
final class Downloads {
    let coordinator = DownloadCoordinator.shared
    var jobs: [SaizenDownloadRecord] = []
    var settings = SaizenDownloadSettings.default
    var error: String?
    var resolving = false
    var status = ""
    var notice: String?
    private var task: Task<Void, Never>?

    init() {
        refresh()
        coordinator.onJobsUpdated = { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        jobs = coordinator.records()
        settings = coordinator.currentSettings()
    }

    func update(_ patch: [String: Any]) {
        coordinator.updateSettings(patch)
        refresh()
    }

    func visible(incognito: Bool, adult: Bool = false) -> [SaizenDownloadRecord] {
        jobs.filter { (adult || $0.isAdult != true) && ($0.isIncognito != true || incognito) }
    }

    func saved(_ id: Int, _ number: Int, incognito: Bool) -> SaizenDownloadRecord? {
        visible(incognito: incognito).first { $0.mediaId == id && $0.episode == number && $0.status == "completed" }
    }

    func saveNext(_ anime: Anime, after episode: Int, incognito: Bool) {
        guard !incognito, !anime.isRestricted, !resolving, anime.hasNext(after: episode),
              UserDefaults.standard.bool(forKey: "autoSave.\(anime.id)"),
              !jobs.contains(where: { $0.mediaId == anime.id && $0.episode == episode + 1 }) else { return }
        let storage = coordinator.storageUsage()
        guard storage["wifiAvailable"] as? Bool == true, (storage["freeBytes"] as? Int64 ?? 0) >= 2_000_000_000 else { return }
        save(anime, episodes: [episode + 1], incognito: false, automatic: true)
    }

    func save(_ anime: Anime, episodes: [Int], incognito: Bool, automatic: Bool = false) {
        guard !resolving else { return }
        let aired = episodes.filter { anime.isEpisodeAired($0) }
        guard !aired.isEmpty else { return }
        let wanted = aired.filter { number in !jobs.contains { $0.mediaId == anime.id && $0.episode == number } }
        guard !wanted.isEmpty else { error = "These episodes are already saved or queued."; return }
        resolving = true
        status = "Finding sources for \(wanted.count) episodes…"
        task = Task {
            defer { resolving = false }
            do {
                let matches = try await StreamResolver.shared.resolveDownloadCandidates(
                    title: anime.name, anilistId: anime.id, episodes: wanted, query: anime.title.romaji,
                    aliases: anime.aliases, expectedEpisodes: anime.episodes, format: anime.format, recordHealth: !incognito)
                try Task.checkCancellation()
                var count = 0
                for number in wanted {
                    guard let source = StreamCandidate.preferred(matches[number] ?? [], quality: settings.preferredQuality) else { continue }
                    try enqueue(anime, episode: number, source: source, incognito: incognito, automatic: automatic)
                    count += 1
                }
                status = count == wanted.count ? "Added \(count) to the queue." : "Added \(count) of \(wanted.count). Some sources were unavailable."
            } catch {
                if !Task.isCancelled { self.error = "Couldn’t save these episodes. Check your modules and connection." }
                status = ""
            }
        }
    }

    func cancelLookup() { task?.cancel(); status = "" }

    func enqueue(_ anime: Anime, episode: Int, source: StreamCandidate, incognito: Bool, automatic: Bool = false) throws {
        guard anime.isEpisodeAired(episode) else { throw URLError(.cannotOpenFile) }
        guard source.isDirectVideo else { throw URLError(.badURL) }
        var payload: [String: Any] = [
            "mediaId": anime.id, "seriesTitle": anime.name, "episode": episode,
            "seasonLabel": OfflineDownloadMeta.seasonLabel(for: anime),
            "source": source.url.absoluteString, "headers": source.headers, "kind": source.kind == .hls ? "hls" : "http",
            "sourceLabel": source.title ?? source.moduleId, "autoSave": automatic, "isIncognito": incognito, "isAdult": anime.isRestricted
        ]
        payload["poster"] = anime.coverImage.large?.absoluteString
        payload["resolution"] = source.quality
        let jobId = try coordinator.enqueue(options: payload)
        if !incognito && !anime.isRestricted {
            OfflineDownloadMeta.saveTitle(anime)
        }
        if !source.subtitleTracks.isEmpty || source.subtitle != nil {
            Task.detached(priority: .utility) {
                await OfflineDownloadMeta.fetchAndSaveSubtitles(jobId: jobId, stream: source)
            }
        }
        refresh()
        if !automatic && !resolving { notice = "Episode \(episode) added to Downloads" }
    }
}

struct QualityPicker: View {
    let downloads: Downloads
    var body: some View {
        Picker("Default quality", selection: Binding(
            get: { downloads.settings.preferredQuality }, set: { downloads.update(["preferredQuality": $0]) }
        )) {
            ForEach(["2160p", "1080p", "720p", "480p"], id: \.self) { Text($0) }
        }
    }
}

