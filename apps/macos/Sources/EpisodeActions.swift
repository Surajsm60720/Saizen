import SwiftUI

struct BatchSave: View {
    let library: Library
    let anime: Anime
    let count: Int
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<Int> = []
    private var available: [Int] {
        let saved = Set(library.downloads.jobs.filter { $0.mediaId == anime.id }.map(\.episode))
        return (1...count).filter { !saved.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Save episodes").font(.ui(22, .bold))
            Text(anime.name)
            QualityPicker(downloads: library.downloads)
            HStack {
                Button("Select all") { selected = Set(available) }
                Button("Clear") { selected.removeAll() }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], alignment: .leading) {
                    ForEach(available, id: \.self) { number in
                        Toggle("EP \(number)", isOn: Binding(
                            get: { selected.contains(number) },
                            set: { if $0 { selected.insert(number) } else { selected.remove(number) } }
                        )).toggleStyle(.checkbox)
                    }
                }
            }
            if available.isEmpty { Text("All episodes are saved or queued.") }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save \(selected.count)") {
                    library.downloads.save(anime, episodes: selected.sorted(), incognito: library.incognito)
                    dismiss()
                }.disabled(selected.isEmpty).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 470, height: 430)
    }
}

struct SourcePicker: View {
    let library: Library
    let anime: Anime
    let episode: Int
    @Environment(\.dismiss) private var dismiss
    @State private var streams: [StreamCandidate] = []
    @State private var failed = false
    @State private var reload = 0
    @State private var selection: StreamCandidate?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Episode \(episode)").font(.ui(22, .bold))
            Text(anime.name).lineLimit(2)
            if !library.modules.hasEnabled {
                Button("Enable a module") { dismiss(); library.openModulesForPlayback() }
            } else if failed {
                Failure(message: "No playable source found.") { reload += 1 }
            } else if streams.isEmpty {
                ProgressView("Finding sources…")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(streams.indices, id: \.self) { index in
                            let stream = streams[index]
                            Button { selection = stream } label: {
                                HStack {
                                    Image(systemName: selection == stream ? "checkmark.circle.fill" : "circle")
                                    Text(library.modules.installed.first { $0.id == stream.moduleId }?.name ?? stream.moduleId)
                                    Spacer()
                                    Text([stream.quality, stream.kind.rawValue.uppercased()].compactMap { $0 }.joined(separator: " · "))
                                }.padding(10).contentShape(Rectangle())
                            }.buttonStyle(PressFeedback())
                        }
                    }
                }
            }
            Spacer()
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    guard let selection else { return }
                    do {
                        try library.downloads.enqueue(anime, episode: episode, source: selection, incognito: library.incognito)
                        dismiss()
                    } catch { library.downloads.error = "Couldn’t save this episode."; dismiss() }
                }.disabled(selection == nil)
                Button("Play") {
                    if let selection { dismiss(); library.watch(anime, episode: episode, source: selection) }
                }.disabled(selection == nil).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 490, height: 390)
        .task(id: reload) {
            guard library.modules.hasEnabled else { return }
            failed = false
            do {
                streams = try await StreamResolver.shared.resolve(
                    title: anime.name, anilistId: anime.id, episode: episode, query: anime.title.romaji,
                    aliases: anime.aliases, expectedEpisodes: anime.episodes, format: anime.format,
                    recordHealth: !library.incognito
                )
                streams = streams.filter(\.isDirectVideo)
                selection = StreamCandidate.preferred(streams, quality: library.downloads.settings.preferredQuality)
                failed = streams.isEmpty
            } catch { failed = true }
        }
    }
}
