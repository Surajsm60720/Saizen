import SwiftUI

/// Save several episodes: pick them one by one, as a range, or all that aren't saved yet.
struct BatchSave: View {
    enum Mode: String, CaseIterable { case choose = "Choose", range = "Range", all = "All" }

    let library: Library
    let anime: Anime
    let count: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @State private var mode = Mode.choose
    @State private var picked: Set<Int> = []
    @State private var from = 1
    @State private var to = 1
    @State private var info: EpisodeInfo?
    @FocusState private var focus: Int?

    static func saveableCount(for anime: Anime, requestedCount: Int) -> Int {
        let limit = anime.episodeCount.map { min(requestedCount, $0) } ?? requestedCount
        return max(0, limit)
    }

    private var airedCount: Int { Self.saveableCount(for: anime, requestedCount: count) }
    private var taken: Set<Int> {
        Set(library.downloads.jobs.filter { $0.mediaId == anime.id }.map(\.episode))
    }
    private var available: [Int] {
        guard airedCount > 0 else { return [] }
        return (1...airedCount).filter { !taken.contains($0) }
    }
    private var chosen: [Int] {
        switch mode {
        case .choose: picked.filter { $0 >= 1 && $0 <= airedCount && !taken.contains($0) }.sorted()
        case .range: available.filter { $0 >= min(from, to) && $0 <= max(from, to) }
        case .all: available
        }
    }

    var body: some View {
        SheetScaffold(title: "Save episodes", subtitle: anime.name) {
            Picker("Episodes to save", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().controlSize(.large)
            if airedCount == 0 {
                EmptyState(symbol: "clock", title: "No aired episodes yet",
                           message: "Check back after an episode airs.")
            } else if available.isEmpty {
                EmptyState(symbol: "checkmark.circle", title: "Everything is saved",
                           message: "Every episode is saved or in the queue.")
            } else {
                switch mode {
                case .choose: chooser
                case .range:
                    GroupedSection(footer: "Saved and queued episodes are skipped.") {
                        GroupedRow(title: "From") {
                            Stepper("Episode \(from)", value: $from, in: 1...airedCount).monospacedDigit()
                        }
                        GroupedRow(title: "To") {
                            Stepper("Episode \(to)", value: $to, in: 1...airedCount).monospacedDigit()
                        }
                    }
                case .all:
                    GroupedSection {
                        GroupedRow(title: "All episodes you haven’t saved",
                                   detail: "\(available.count) of \(airedCount) episodes. Saved and queued episodes are skipped.")
                    }
                }
            }
            GroupedSection {
                GroupedRow(title: "Quality") {
                    QualityPicker(downloads: library.downloads).labelsHidden().fixedSize()
                }
            }
        } actions: {
            Text("\(chosen.count) selected").font(.ui(13)).foregroundStyle(Color.text2).monospacedDigit()
            Spacer()
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SecondaryButtonStyle())
            Button(chosen.count == 1 ? "Save 1 episode" : "Save \(chosen.count) episodes") {
                library.downloads.save(anime, episodes: chosen, incognito: library.incognito)
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(chosen.isEmpty || library.downloads.resolving)
            .keyboardShortcut(.defaultAction)
        }
        .frame(width: 520, height: 560)
        .task {
            to = min(max(airedCount, 1), 12)
            if anime.id > 0 { info = await EpisodeInfo.load(anime.id) }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Select all") { picked = Set(available) }.keyboardShortcut("a", modifiers: .command)
                Button("Clear") { picked.removeAll() }.disabled(picked.isEmpty)
                Spacer()
            }
            .buttonStyle(PressFeedback()).font(.ui(13, .medium)).foregroundStyle(appearance.accent)
            .padding(.horizontal, 16)
            GroupedSection {
                ForEach(1...airedCount, id: \.self) { number in
                    let unavailable = taken.contains(number)
                    let on = picked.contains(number)
                    Button {
                        if on { picked.remove(number) } else { picked.insert(number) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: unavailable ? "checkmark.circle" : on ? "checkmark.circle.fill" : "circle")
                                .font(.ui(20))
                                .foregroundStyle(on && !unavailable ? appearance.accent : Color.text3)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(name(number)).font(.ui(14)).lineLimit(1)
                                if unavailable { Text("Saved or queued").font(.ui(12)).foregroundStyle(Color.text2) }
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                    .disabled(unavailable)
                    .accessibilityLabel(name(number))
                    .accessibilityValue(unavailable ? "Saved or queued" : on ? "Selected" : "Not selected")
                }
            }
        }
    }

    private func name(_ number: Int) -> String {
        if let title = info?.episodes[String(number)]?.name, !title.isEmpty { return "\(number). \(title)" }
        return "Episode \(number)"
    }
}

/// Lists verified sources as they arrive, keeps rows where they first appeared and keeps the choice made.
struct SourcePicker: View {
    let library: Library
    let anime: Anime
    let episode: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(Appearance.self) private var appearance
    @State private var streams: [StreamCandidate] = []
    @State private var finished = false
    @State private var failed = false
    @State private var reload = 0
    @State private var selection: StreamCandidate?
    @State private var info: EpisodeInfo.Episode?
    @FocusState private var focused: Bool

    private var modules: Modules { library.modules }
    private var checking: Int { modules.installed.filter(\.enabled).count }
    private var unreleased: Bool { !anime.isEpisodeAired(episode) }

    var body: some View {
        SheetScaffold(title: "Episode \(episode)", subtitle: anime.name) {
            header
            if unreleased {
                GroupedSection {
                    GroupedRow(title: "Episode \(episode) hasn’t aired yet", symbol: "clock",
                               detail: anime.airDateLabel(for: episode))
                }
            } else if !modules.hasEnabled {
                GroupedSection {
                    GroupedRow(title: "No sources are turned on", symbol: "exclamationmark.triangle",
                               detail: "Install or turn on a source to watch.")
                    manageModules
                }
            } else if failed || (finished && streams.isEmpty) {
                GroupedSection {
                    GroupedRow(title: failed ? "Couldn’t check sources" : "No source opened this episode",
                               symbol: "exclamationmark.triangle",
                               detail: failed ? "Check your connection and try again." : "Try again, or turn on another source.")
                    Button { reload += 1 } label: {
                        GroupedRow(title: "Try again", symbol: "arrow.clockwise").contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                    manageModules
                }
            } else {
                progress
                if !streams.isEmpty { list }
            }
        } actions: {
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SecondaryButtonStyle())
            Button("Save", systemImage: "arrow.down.circle") { save() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut("s", modifiers: .command)
                .disabled(selection == nil || unreleased)
                .help("Save for offline (⌘S)")
            Button("Play", systemImage: "play.fill") {
                if let selection, !unreleased { dismiss(); library.watch(anime, episode: episode, source: selection) }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(selection == nil || unreleased)
            .keyboardShortcut(.defaultAction)
        }
        .frame(width: 520, height: 560)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.downArrow) { step(1); return .handled }
        .onKeyPress(.upArrow) { step(-1); return .handled }
        .onAppear { focused = true }
        .task { if anime.id > 0 { info = await EpisodeInfo.load(anime.id)?.episodes[String(episode)] } }
        // Structured: closing the sheet cancels the lookup.
        .task(id: reload) { await find() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Artwork(url: info?.image ?? anime.bannerImage ?? anime.coverImage.large)
                .frame(width: 150, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(info?.name ?? "Episode \(episode)").font(.ui(15, .semibold)).lineLimit(2)
                if let overview = info?.overview, !overview.isEmpty {
                    Text(overview).font(.ui(12)).foregroundStyle(Color.text2).lineLimit(3)
                } else if let runtime = info?.runtime {
                    Text("\(runtime) min").font(.ui(12)).foregroundStyle(Color.text2)
                }
            }
        }
    }

    private var manageModules: some View {
        Button { dismiss(); library.openModulesForPlayback() } label: {
            GroupedRow(title: "Manage sources", symbol: "shippingbox") { Chevron() }.contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
    }

    @ViewBuilder private var progress: some View {
        if !finished {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(streams.isEmpty ? "Checking \(checking) \(checking == 1 ? "source" : "sources")…"
                                     : "Found \(streams.count). Still checking others…")
                    .font(.ui(13)).foregroundStyle(Color.text2)
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
        }
    }

    private var list: some View {
        GroupedSection(header: finished ? "Choose a source · \(streams.count) found" : "Choose a source",
                       footer: "Sources are listed as they’re checked. New ones are added at the bottom.") {
            ForEach(streams.indices, id: \.self) { index in
                let stream = streams[index]
                let on = selection == stream
                Button { selection = stream } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(moduleName(stream)).font(.ui(14))
                            Text(details(stream)).font(.ui(12)).foregroundStyle(Color.text2)
                            if stream.incomplete == true {
                                Text("Some episodes are missing").font(.ui(12)).foregroundStyle(.orange)
                            }
                        }
                        Spacer()
                        if let quality = stream.quality, !quality.isEmpty {
                            Text(quality).font(.ui(13)).foregroundStyle(Color.text2).monospacedDigit()
                        }
                        Image(systemName: "checkmark").font(.ui(14, .bold))
                            .foregroundStyle(appearance.accent).opacity(on ? 1 : 0).frame(width: 18)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback())
                .accessibilityLabel("\(moduleName(stream)), \(details(stream))\(stream.quality.map { ", \($0)" } ?? "")")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func find() async {
        guard !unreleased, modules.hasEnabled else { return }
        failed = false
        finished = false
        streams = []
        selection = nil
        do {
            let final = try await StreamResolver.shared.resolve(
                title: anime.name, anilistId: anime.id, episode: episode, query: anime.title.romaji,
                aliases: anime.aliases, expectedEpisodes: anime.episodes, format: anime.format,
                recordHealth: !library.incognito
            ) { ready in
                if !Task.isCancelled { merge(ready) }
            }
            guard !Task.isCancelled else { return }
            merge(final)
            finished = true
        } catch {
            guard !Task.isCancelled else { return }
            failed = streams.isEmpty
            finished = true
        }
    }

    /// Appends sources that aren't listed yet. Existing rows never move and the choice is kept.
    private func merge(_ ready: [StreamCandidate]) {
        let fresh = ready.filter { candidate in
            candidate.isDirectVideo && !streams.contains { $0.url == candidate.url && $0.moduleId == candidate.moduleId }
        }
        guard !fresh.isEmpty else { return }
        streams += fresh
        if selection == nil {
            selection = StreamCandidate.preferred(streams, quality: library.downloads.settings.preferredQuality)
        }
    }

    private func step(_ offset: Int) {
        guard !streams.isEmpty else { return }
        let index = selection.flatMap { current in streams.firstIndex { $0 == current } } ?? (offset > 0 ? -1 : streams.count)
        selection = streams[max(0, min(streams.count - 1, index + offset))]
    }

    private func save() {
        guard let selection else { return }
        do {
            try library.downloads.enqueue(anime, episode: episode, source: selection, incognito: library.incognito)
            dismiss()
        } catch {
            library.downloads.error = "Couldn’t save this episode."
            dismiss()
        }
    }

    private func moduleName(_ stream: StreamCandidate) -> String {
        modules.installed.first { $0.id == stream.moduleId }?.name ?? stream.moduleId
    }

    private func details(_ stream: StreamCandidate) -> String {
        var parts = [stream.kind == .other ? "Video" : stream.kind.rawValue.uppercased()]
        if let title = stream.title?.trimmingCharacters(in: .whitespaces), !title.isEmpty,
           title.caseInsensitiveCompare(moduleName(stream)) != .orderedSame, title.count <= 40 {
            parts.append(title)
        }
        if !stream.subtitleTracks.isEmpty || stream.subtitle != nil { parts.append("Subtitles") }
        return parts.joined(separator: " · ")
    }
}

/// Add or edit the title on the connected lists.
struct ListEntrySheet: View {
    let library: Library
    let anime: Anime
    @State var entry: ListEntry
    @State private var deleting = false
    @Environment(\.dismiss) private var dismiss
    private var isNew: Bool { !library.trackers.contains(anime) }
    private var total: Int { anime.episodes ?? 9999 }

    var body: some View {
        SheetScaffold(title: isNew ? "Add to list" : "Edit list entry", subtitle: anime.name) {
            GroupedSection {
                GroupedRow(title: "Status") {
                    Picker("Status", selection: $entry.status) {
                        ForEach(ListStatus.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.labelsHidden().fixedSize()
                }
                GroupedRow(title: "Score") {
                    Picker("Score", selection: $entry.score) {
                        Text("Unrated").tag(0)
                        ForEach((1...10).reversed(), id: \.self) { Text("\($0)").tag($0) }
                    }.labelsHidden().fixedSize()
                }
                GroupedRow(title: "Progress") {
                    Text(anime.episodes.map { "\(entry.progress) / \($0)" } ?? "\(entry.progress)")
                        .foregroundStyle(Color.text2).monospacedDigit()
                    Stepper("Episodes watched", value: $entry.progress, in: 0...total).labelsHidden()
                }
                GroupedRow(title: "Rewatched") {
                    Text("\(entry.rewatches)").foregroundStyle(Color.text2).monospacedDigit()
                    Stepper("Rewatches", value: $entry.rewatches, in: 0...999).labelsHidden()
                }
            }
            if !isNew {
                GroupedSection {
                    Button { deleting = true } label: {
                        GroupedRow(title: "Delete entry", symbol: "trash").foregroundStyle(.red).contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                }
            }
            if !library.trackers.message.isEmpty {
                Text(library.trackers.message).font(.ui(12)).foregroundStyle(Color.text2).padding(.horizontal, 16)
            }
        } actions: {
            if library.trackers.busy { ProgressView().controlSize(.small) }
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SecondaryButtonStyle())
            Button(isNew ? "Add" : "Save") { submit(entry) }.keyboardShortcut(.defaultAction).buttonStyle(PrimaryButtonStyle())
        }
        .frame(width: 460)
        .disabled(library.trackers.busy)
        .alert("Delete entry?", isPresented: $deleting) {
            Button("Delete", role: .destructive) { submit(nil) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Removes this title from your connected lists and Continue Watching.") }
    }

    private func submit(_ value: ListEntry?) {
        Task {
            if await library.trackers.edit(anime, entry: value) {
                if value == nil || value?.status == .completed || value?.status == .dropped { library.history.remove(anime.id) }
                dismiss()
            }
        }
    }
}
