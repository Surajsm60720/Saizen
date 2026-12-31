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

struct DownloadBrowser: View {
    let library: Library
    @State private var removing: SaizenDownloadRecord?
    @State private var clearing = false
    @State private var usage: [String: Any] = [:]
    private var downloads: Downloads { library.downloads }

    var body: some View {
        let jobs = downloads.visible(incognito: library.incognito, adult: library.adultMode)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Downloads").font(.ui(28, .bold))
                if !downloads.status.isEmpty {
                    HStack {
                        Text(downloads.status)
                        if downloads.resolving { Button("Cancel") { downloads.cancelLookup() } }
                    }
                }
                Text("Queue").font(.sectionTitle).padding(.top, 8)
                let queued = jobs.filter { $0.status != "completed" }
                if queued.isEmpty { Text("No downloads in progress.").foregroundStyle(.secondary) }
                ForEach(queued, id: \.id) { job in
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(job.seriesTitle) · Episode \(job.episode)").bold()
                            ProgressView(value: max(0, min(1, job.progress)))
                            Text(job.error ?? "\(job.status.capitalized) · \(Int(job.progress * 100))% · \(size(job.downloaded))")
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if job.status == "paused" || job.status == "failed" {
                            Button(job.status == "paused" ? "Resume" : "Retry") { downloads.coordinator.resume(id: job.id) }
                        } else {
                            Button("Pause") { downloads.coordinator.pause(id: job.id) }
                        }
                        Button("Cancel") { removing = job }
                    }
                }
                Divider()
                Text("Saved on this Mac").font(.sectionTitle).padding(.top, 8)
                let saved = jobs.filter { $0.status == "completed" }
                if saved.isEmpty { Text("Choose Save on an episode to watch offline.").foregroundStyle(.secondary) }
                ForEach(saved, id: \.id) { job in
                    HStack {
                        Artwork(url: job.poster.flatMap(URL.init(string:))).frame(width: 46, height: 66).clipShape(RoundedRectangle(cornerRadius: 7))
                        VStack(alignment: .leading) {
                            Text(job.seriesTitle).bold()
                            Text("Episode \(job.episode) · \(size(job.size))").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Play", systemImage: "play.fill") { library.playSaved(job) }
                        Button("Delete", systemImage: "trash") { removing = job }.labelStyle(.iconOnly)
                    }
                }
                Divider()
                Text("Storage").font(.sectionTitle).padding(.top, 8)
                Text("Saved \(size(usage["libraryBytes"] as? Int64 ?? 0))  ·  Cache \(size(usage["cacheBytes"] as? Int64 ?? 0))  ·  Free \(size(usage["freeBytes"] as? Int64 ?? 0))")
                let path = downloads.coordinator.folderPath()
                Text(path == SaizenStorage.defaultDownloadsDir.path ? "Saizen Downloads" : path)
                    .foregroundStyle(.secondary).textSelection(.enabled)
                HStack {
                    Button("Choose folder") { chooseFolder() }
                    Button("Use default") { _ = try? downloads.coordinator.resetFolder(); updateUsage() }
                }.disabled(!downloads.jobs.isEmpty)
                if !downloads.jobs.isEmpty { Text("Remove saved episodes and finish the queue to change folders.").foregroundStyle(.secondary) }
                Button("Clear cache") { clearing = true }
                Divider()
                Text("Preferences").font(.sectionTitle).padding(.top, 8)
                Toggle("Wi-Fi or Ethernet only", isOn: Binding(
                    get: { downloads.settings.wifiOnly }, set: { downloads.update(["wifiOnly": $0]) }
                )).toggleStyle(.switch)
                Stepper("Parallel downloads   \(downloads.settings.maxParallelDownloads)", value: Binding(
                    get: { downloads.settings.maxParallelDownloads }, set: { downloads.update(["maxParallelDownloads": $0]) }
                ), in: 1...3)
                QualityPicker(downloads: downloads)
            }
            .padding(.horizontal, 32).padding(.bottom, 32)
            .frame(maxWidth: 850, alignment: .leading)
        }
        .padding(.top, 96)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.cinema)
        .task(id: jobs.map(\.status)) { updateUsage() }
        .alert("Clear cache?", isPresented: $clearing) {
            Button("Clear cache", role: .destructive) { downloads.coordinator.clearCache(); downloads.refresh(); updateUsage() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Saved episodes and active downloads stay on your Mac.") }
        .alert(removing?.status == "completed" ? "Delete episode?" : "Cancel download?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { job in
            Button(job.status == "completed" ? "Delete" : "Cancel download", role: .destructive) {
                if job.status == "completed" { downloads.coordinator.deleteLibrary(ids: [job.id]) }
                else { downloads.coordinator.cancel(id: job.id) }
                downloads.refresh()
            }
            Button("Keep", role: .cancel) {}
        } message: { job in Text("\(job.seriesTitle) · Episode \(job.episode)") }
    }

    private func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

    private func updateUsage() { usage = downloads.coordinator.storageUsage() }

    private func chooseFolder() {
        let picker = NSOpenPanel()
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.canCreateDirectories = true
        guard picker.runModal() == .OK, let folder = picker.url else { return }
        do { try downloads.coordinator.chooseFolder(folder); updateUsage() }
        catch { downloads.error = "Choose a local folder you can write to." }
    }
}
