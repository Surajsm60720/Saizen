import Network
import SwiftUI

/// Whether the Mac has a network path, so Downloads can say saved episodes still play.
@MainActor
@Observable
final class Connectivity {
    static let shared = Connectivity()
    private(set) var online = true
    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            Task { @MainActor in Connectivity.shared.online = online }
        }
        monitor.start(queue: DispatchQueue(label: "app.saizen.connectivity"))
    }
}

struct DownloadBrowser: View {
    private enum Removal: Identifiable {
        case cancel(SaizenDownloadRecord), episode(SaizenDownloadRecord), show(String, [SaizenDownloadRecord])
        var id: String {
            switch self {
            case .cancel(let job), .episode(let job): job.id
            case .show(let title, _): "show-" + title
            }
        }
    }

    let library: Library
    @Environment(Appearance.self) private var appearance
    @State private var removal: Removal?
    @State private var clearing = false
    @State private var usage: [String: Any] = [:]
    @State private var collapsed: Set<Int> = []
    private var downloads: Downloads { library.downloads }
    private var connectivity: Connectivity { .shared }

    var body: some View {
        let jobs = downloads.visible(incognito: library.incognito, adult: library.adultMode)
        let queued = jobs.filter { $0.status != "completed" }
        let saved = jobs.filter { $0.status == "completed" }
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Downloads").font(.ui(28, .bold)).accessibilityAddTraits(.isHeader)
                    Text(freeLine).font(.ui(13)).foregroundStyle(Color.text2)
                }
                if !connectivity.online {
                    GroupedSection {
                        GroupedRow(title: "You’re offline", symbol: "wifi.slash",
                                   detail: "Saved episodes still play. The queue continues when you’re back online.")
                    }
                }
                if !downloads.status.isEmpty {
                    GroupedSection {
                        GroupedRow(title: downloads.status, symbol: downloads.resolving ? nil : "checkmark.circle") {
                            if downloads.resolving {
                                ProgressView().controlSize(.small)
                                Button("Cancel") { downloads.cancelLookup() }
                            }
                        }
                    }
                }
                if !queued.isEmpty { queue(queued) }
                savedSection(saved)
                storage
                preferences
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, Metrics.margin).padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 96)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.cinema)
        .task(id: jobs.map(\.status)) { updateUsage() }
        .alert("Clear cache?", isPresented: $clearing) {
            Button("Clear cache", role: .destructive) { downloads.coordinator.clearCache(); downloads.refresh(); updateUsage() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Saved episodes and downloads in progress stay on your Mac.") }
        .alert(removalTitle, isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
               presenting: removal) { item in
            switch item {
            case .cancel(let job):
                Button("Cancel download", role: .destructive) {
                    OfflineDownloadMeta.removeSubtitles(jobId: job.id)
                    downloads.coordinator.cancel(id: job.id)
                    downloads.refresh()
                }
                Button("Keep downloading", role: .cancel) {}
            case .episode(let job):
                Button("Delete", role: .destructive) { delete([job]) }
                Button("Cancel", role: .cancel) {}
            case .show(_, let jobs):
                Button("Delete \(jobs.count) episodes", role: .destructive) { delete(jobs) }
                Button("Cancel", role: .cancel) {}
            }
        } message: { item in
            switch item {
            case .cancel(let job): Text("\(job.seriesTitle), episode \(job.episode). The part already downloaded is removed.")
            case .episode(let job): Text("Delete episode \(job.episode) of \(job.seriesTitle) from this Mac?")
            case .show(let title, let jobs): Text("Delete all \(jobs.count) episodes of \(title) from this Mac?")
            }
        }
    }

    private var removalTitle: String {
        switch removal {
        case .cancel: "Cancel download?"
        case .episode: "Delete episode?"
        case .show: "Delete show?"
        case nil: ""
        }
    }

    private var freeLine: String {
        let free = usage["freeBytes"] as? Int64 ?? 0
        var line = free > 0 ? "\(size(free)) free on this Mac" : "Saved episodes play without a connection"
        if library.incognito { line += " · Incognito downloads are shown" }
        return line
    }

    // MARK: Queue

    private func queue(_ jobs: [SaizenDownloadRecord]) -> some View {
        let running = jobs.contains { $0.status == "downloading" || $0.status == "queued" }
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Queue").font(.ui(13)).foregroundStyle(Color.text2).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(running ? "Pause all" : "Resume all") {
                    for job in jobs {
                        if running, job.status == "downloading" || job.status == "queued" { downloads.coordinator.pause(id: job.id) }
                        if !running, job.status == "paused" { downloads.coordinator.resume(id: job.id) }
                    }
                    downloads.refresh()
                }
                .buttonStyle(PressFeedback()).font(.ui(13, .semibold)).foregroundStyle(appearance.accent)
                .disabled(!running && !jobs.contains { $0.status == "paused" })
            }
            .padding(.horizontal, 16)
            GroupedSection(footer: downloads.settings.wifiOnly ? "Downloads wait for Wi-Fi or Ethernet." : nil) {
                ForEach(jobs, id: \.id) { job in queueRow(job) }
            }
        }
    }

    private func queueRow(_ job: SaizenDownloadRecord) -> some View {
        let fraction = max(0, min(1, job.progress))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                thumbnail(job.poster)
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.seriesTitle).font(.ui(14)).lineLimit(1)
                    Text("Episode \(job.episode) · \(statusLabel(job))").font(.ui(12))
                        .foregroundStyle(job.status == "failed" ? Color.orange : Color.text2).lineLimit(2)
                    Text(transferLine(job)).font(.ui(12)).foregroundStyle(Color.text2).monospacedDigit()
                }
                Spacer(minLength: 8)
                switch job.status {
                case "paused":
                    roundButton("Resume", symbol: "play.fill") { downloads.coordinator.resume(id: job.id); downloads.refresh() }
                case "failed":
                    roundButton("Retry", symbol: "arrow.clockwise") { downloads.coordinator.resume(id: job.id); downloads.refresh() }
                default:
                    roundButton("Pause", symbol: "pause.fill") { downloads.coordinator.pause(id: job.id); downloads.refresh() }
                }
                Button { removal = .cancel(job) } label: {
                    Image(systemName: "xmark.circle.fill").font(.ui(22)).foregroundStyle(Color.text2)
                }
                .buttonStyle(PressFeedback())
                .accessibilityLabel("Cancel download")
                .help("Cancel download")
            }
            ProgressBar(value: fraction, tint: job.status == "failed" ? .orange : nil)
                .accessibilityElement().accessibilityLabel("Progress").accessibilityValue("\(Int(fraction * 100)) percent")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(job.seriesTitle), episode \(job.episode)")
    }

    private func statusLabel(_ job: SaizenDownloadRecord) -> String {
        switch job.status {
        case "downloading": "Downloading"
        case "queued": "Waiting"
        case "paused": "Paused"
        case "failed": job.error.map { "Stopped. \($0)" } ?? "Stopped. Try again."
        default: job.status.capitalized
        }
    }

    private func transferLine(_ job: SaizenDownloadRecord) -> String {
        var parts: [String] = []
        if job.size > 0 { parts.append("\(size(job.downloaded)) of \(size(job.size))") }
        else if job.downloaded > 0 { parts.append(size(job.downloaded)) }
        else { parts.append("\(Int(max(0, min(1, job.progress)) * 100))%") }
        if job.status == "downloading", job.speed > 0 { parts.append("\(size(job.speed))/s") }
        return parts.joined(separator: " · ")
    }

    private func roundButton(_ label: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.ui(13, .semibold)) }
            .buttonStyle(RoundIconButtonStyle(size: 34))
            .accessibilityLabel(label)
            .help(label)
    }

    // MARK: Saved

    @ViewBuilder private func savedSection(_ saved: [SaizenDownloadRecord]) -> some View {
        let shows = Dictionary(grouping: saved, by: \.mediaId)
            .map { (id: $0.key, jobs: $0.value.sorted { $0.episode < $1.episode }) }
            .sorted { ($0.jobs.map(\.date).max() ?? 0) > ($1.jobs.map(\.date).max() ?? 0) }
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Saved on this Mac").font(.ui(13)).foregroundStyle(Color.text2).accessibilityAddTraits(.isHeader)
                Spacer()
                if !saved.isEmpty {
                    Text("\(saved.count) · \(size(saved.reduce(0) { $0 + $1.size }))")
                        .font(.ui(13)).foregroundStyle(Color.text2).monospacedDigit()
                }
            }
            .padding(.horizontal, 16)
            if shows.isEmpty {
                GroupedSection {
                    GroupedRow(title: "Nothing saved yet", symbol: "arrow.down.circle",
                               detail: "Choose Save on an episode to watch it without a connection.")
                    Button { library.navigate(.search) } label: {
                        GroupedRow(title: "Find something to watch", symbol: "magnifyingglass") { Chevron() }.contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                }
            } else {
                GroupedSection {
                    ForEach(shows, id: \.id) { show in
                        showRows(show.id, show.jobs)
                    }
                }
            }
        }
    }

    static func groupedBySeason(_ jobs: [SaizenDownloadRecord]) -> [(season: String, jobs: [SaizenDownloadRecord])] {
        Dictionary(grouping: jobs) { record in
            let trimmed = record.seasonLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "Season 1" : trimmed
        }
        .map { (season: $0.key, jobs: $0.value.sorted { $0.episode < $1.episode }) }
        .sorted { $0.season.localizedStandardCompare($1.season) == .orderedAscending }
    }

    @ViewBuilder private func showRows(_ id: Int, _ jobs: [SaizenDownloadRecord]) -> some View {
        let open = !collapsed.contains(id)
        let title = jobs.first?.seriesTitle ?? "Saved"
        let seasons = Self.groupedBySeason(jobs)
        Button {
            if open { collapsed.insert(id) } else { collapsed.remove(id) }
        } label: {
            HStack(spacing: 12) {
                thumbnail(jobs.first?.poster)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(14, .semibold)).lineLimit(1)
                    Text("\(jobs.count == 1 ? "1 episode" : "\(jobs.count) episodes") · \(size(jobs.reduce(0) { $0 + $1.size }))")
                        .font(.ui(12)).foregroundStyle(Color.text2)
                }
                Spacer()
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.ui(13, .semibold)).foregroundStyle(Color.text3)
            }
            .padding(.horizontal, 16).padding(.vertical, 10).contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .accessibilityLabel(title)
        .accessibilityValue(open ? "Expanded" : "Collapsed")
        .accessibilityHint("Shows or hides saved episodes")
        if open {
            let showSeasonHeaders = seasons.count > 1 || (seasons.first?.season != "Season 1")
            ForEach(seasons, id: \.season) { group in
                if showSeasonHeaders {
                    Text(group.season)
                        .font(.ui(12, .semibold))
                        .foregroundStyle(Color.text2)
                        .padding(.leading, 74)
                        .padding(.trailing, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 2)
                }
                ForEach(group.jobs, id: \.id) { job in
                    HStack(spacing: 12) {
                        Button { library.playSaved(job) } label: { Image(systemName: "play.fill").font(.ui(13)) }
                            .buttonStyle(RoundIconButtonStyle(size: 34))
                            .accessibilityLabel("Play episode \(job.episode)")
                            .help("Play")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(job.episodeTitle.map { "\(job.episode). \($0)" } ?? "Episode \(job.episode)").font(.ui(14)).lineLimit(1)
                            Text([size(job.size), job.resolution, job.sourceLabel].compactMap { $0 }.filter { !$0.isEmpty }
                                .joined(separator: " · "))
                                .font(.ui(12)).foregroundStyle(Color.text2).lineLimit(1)
                        }
                        Spacer()
                        Button { removal = .episode(job) } label: { Image(systemName: "trash").font(.ui(15)) }
                            .buttonStyle(PressFeedback()).foregroundStyle(.red)
                            .accessibilityLabel("Delete episode \(job.episode)")
                            .help("Delete")
                    }
                    .padding(.leading, 74).padding(.trailing, 16).padding(.vertical, 8)
                    .contextMenu {
                        Button("Play") { library.playSaved(job) }
                        Button("Delete…", role: .destructive) { removal = .episode(job) }
                    }
                }
            }
            if jobs.count > 1 {
                Button { removal = .show(title, jobs) } label: {
                    Text("Delete show").font(.ui(14)).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 74).frame(minHeight: 40).contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback())
            }
        }
    }

    private func thumbnail(_ poster: String?) -> some View {
        Artwork(url: poster.flatMap(URL.init(string:)))
            .frame(width: 46, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func delete(_ jobs: [SaizenDownloadRecord]) {
        for job in jobs { OfflineDownloadMeta.removeSubtitles(jobId: job.id) }
        downloads.coordinator.deleteLibrary(ids: jobs.map(\.id))
        downloads.refresh()
        updateUsage()
    }

    // MARK: Storage and preferences

    private var storage: some View {
        let path = downloads.coordinator.folderPath()
        let busy = !downloads.jobs.isEmpty
        let hidden = busy && downloads.visible(incognito: library.incognito, adult: library.adultMode).isEmpty
        return GroupedSection(header: "Storage",
                              footer: hidden ? "Some downloads are hidden. Delete them to change folders."
                                  : busy ? "Delete saved episodes and finish the queue to change folders. Clearing the cache keeps saved episodes."
                                           : "Clearing the cache keeps saved episodes.") {
            GroupedRow(title: "Download folder", detail: path == SaizenStorage.defaultDownloadsDir.path ? "Saizen Downloads" : path) {
                Menu {
                    Button("Choose folder…", systemImage: "folder") { chooseFolder() }
                    Button("Use default folder", systemImage: "arrow.uturn.backward") {
                        do { _ = try downloads.coordinator.resetFolder(); updateUsage() }
                        catch { downloads.error = "Couldn’t switch to the default folder." }
                    }
                } label: { Image(systemName: "ellipsis.circle").font(.ui(18)) }
                .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
                .disabled(busy)
                .accessibilityLabel("Change download folder")
            }
            GroupedRow(title: "Saved episodes") {
                Text(size(usage["libraryBytes"] as? Int64 ?? 0)).foregroundStyle(Color.text2).monospacedDigit()
            }
            GroupedRow(title: "Cache") {
                Text(size(usage["cacheBytes"] as? Int64 ?? 0)).foregroundStyle(Color.text2).monospacedDigit()
                Button("Clear") { clearing = true }.accessibilityLabel("Clear cache")
                    .disabled((usage["cacheBytes"] as? Int64 ?? 0) == 0)
            }
        }
    }

    private var preferences: some View {
        GroupedSection(header: "Preferences", footer: "Downloads use the closest quality a source offers.") {
            ToggleRow(title: "Wi-Fi or Ethernet only", isOn: Binding(
                get: { downloads.settings.wifiOnly }, set: { downloads.update(["wifiOnly": $0]) }
            ))
            GroupedRow(title: "Parallel downloads") {
                Text("\(downloads.settings.maxParallelDownloads)").foregroundStyle(Color.text2).monospacedDigit()
                Stepper("Parallel downloads", value: Binding(
                    get: { downloads.settings.maxParallelDownloads }, set: { downloads.update(["maxParallelDownloads": $0]) }
                ), in: 1...3).labelsHidden()
            }
            GroupedRow(title: "Preferred quality") {
                QualityPicker(downloads: downloads).labelsHidden().fixedSize()
            }
        }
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
