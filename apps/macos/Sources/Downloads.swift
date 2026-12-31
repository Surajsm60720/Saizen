import SwiftUI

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
        let wanted = episodes.filter { number in !jobs.contains { $0.mediaId == anime.id && $0.episode == number } }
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
        guard source.isDirectVideo else { throw URLError(.badURL) }
        var payload: [String: Any] = [
            "mediaId": anime.id, "seriesTitle": anime.name, "episode": episode,
            "source": source.url.absoluteString, "headers": source.headers, "kind": source.kind == .hls ? "hls" : "http",
            "sourceLabel": source.title ?? source.moduleId, "autoSave": automatic, "isIncognito": incognito, "isAdult": anime.isRestricted
        ]
        payload["poster"] = anime.coverImage.large?.absoluteString
        payload["resolution"] = source.quality
        _ = try coordinator.enqueue(options: payload)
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

