import SwiftUI
import CryptoKit

/// The separate catalog never enters regular search, tracker or history storage.
struct AdultBrowser: View {
    struct Title: Identifiable {
        let id: String
        let name: String
        let image: URL?
        init?(_ row: [String: Any]) {
            guard let url = (row["url"] ?? row["href"]) as? String, !url.isEmpty else { return nil }
            id = url
            name = (row["title"] ?? row["name"]) as? String ?? "Untitled"
            image = ((row["image"] ?? row["poster"] ?? row["cover"]) as? String).flatMap(URL.init(string:))
        }
    }

    let library: Library
    @AppStorage("adultPrimary") private var selection = ""
    @State private var query = ""
    @State private var sections: [(String, [Title])] = []
    @State private var genres: [String] = []
    @State private var title: Title?
    @State private var episodes: [Title] = []
    @State private var error = ""
    @State private var loading = false
    @State private var loadingEpisode = false
    @State private var request: Task<Void, Never>?
    @State private var reload = 0
    private var modules: [InstalledModule] { library.adultModules.installed.filter(\.enabled) }
    private var source: InstalledModule? { modules.first { $0.id == selection } ?? modules.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Adult").font(.ui(28, .bold))
                Spacer()
                if let source {
                    Picker("Source", selection: Binding(get: { source.id }, set: { selection = $0; title = nil })) {
                        ForEach(modules, id: \.id) { Text($0.name).tag($0.id) }
                    }.fixedSize()
                }
                Button("Modules") { library.navigate(.adultModules) }
                Button("Refresh", systemImage: "arrow.clockwise") { reload += 1 }.labelStyle(.iconOnly)
            }
            if source == nil {
                Text("Enable an adult module to browse.").foregroundStyle(.secondary)
            } else if let title {
                Button("Back to results", systemImage: "chevron.left") { titleBack() }
                Text(title.name).font(.ui(22, .bold))
                ScrollView {
                    ForEach(episodes.indices, id: \.self) { index in
                        HStack {
                            Text("Episode \(index + 1)")
                            Spacer()
                            Button("Save") { resolve(title, number: index + 1, save: true) }
                            Button("Play") { resolve(title, number: index + 1, save: false) }
                        }.disabled(loadingEpisode).padding(8)
                    }
                }
            } else {
                TextField("Search", text: $query).textFieldStyle(.roundedBorder)
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(genres, id: \.self) { genre in
                            Button(genre) { query = genre }
                        }
                    }
                }.scrollIndicators(.hidden)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(sections.indices, id: \.self) { i in
                            Text(sections[i].0).font(.sectionTitle)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 148))]) {
                                ForEach(sections[i].1) { hit in
                                    Button { title = hit } label: {
                                        VStack {
                                            Artwork(url: hit.image).aspectRatio(0.7, contentMode: .fit)
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                            Text(hit.name).lineLimit(2, reservesSpace: true)
                                        }
                                    }.buttonStyle(PressFeedback())
                                }
                            }
                        }
                    }
                }
            }
            if loading || loadingEpisode { ProgressView().controlSize(.small) }
            if !error.isEmpty { Text(error).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32).padding(.top, 96)
        .task(id: [source?.id ?? "", query, title?.id ?? "", String(reload)]) { await load() }
        .onDisappear { request?.cancel() }
    }

    private func titleBack() {
        request?.cancel()
        title = nil
        episodes = []
    }

    private func session() async throws -> ModuleResolveSession {
        guard library.adultMode, let source, source.nsfw, source.enabled else { throw URLError(.badURL) }
        let code = try await ModuleStore.shared.loadScriptSource(for: source.id)
        return try ModuleResolveSession(moduleId: source.id, scriptSource: code, baseURL: source.baseUrl.flatMap(URL.init(string:)))
    }

    private func unique(_ rows: [[String: Any]]) -> [Title] {
        var seen: Set<String> = []
        return rows.compactMap(Title.init).filter { seen.insert($0.id).inserted }
    }

    private func load() async {
        guard source != nil else { return }
        loading = true
        error = ""
        defer { if !Task.isCancelled { loading = false } }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let runtime = try await session()
            defer { runtime.teardown() }
            if let title {
                let rows = try await runtime.extractEpisodes(title.id)
                try Task.checkCancellation()
                episodes = unique(rows)
                if episodes.isEmpty { error = "No episodes found." }
            } else if !query.isEmpty {
                let hits = unique(try await runtime.searchResults(query))
                try Task.checkCancellation()
                sections = [("Results", hits)]
                if hits.isEmpty { error = "No matches. Try another title." }
            } else {
                let rows = try await runtime.getHomeSections()
                let tags = try await runtime.getGenres()
                try Task.checkCancellation()
                genres = Array(Set(tags.compactMap { $0["name"] as? String })).sorted()
                sections = rows.compactMap { row in
                    guard let items = row["items"] as? [[String: Any]] else { return nil }
                    return (row["title"] as? String ?? "Browse", unique(items))
                }
                if sections.isEmpty { error = "Search for a title or select a genre." }
            }
        } catch { if !Task.isCancelled { self.error = "Couldn’t load this source. Try again." } }
    }

    private func resolve(_ title: Title, number: Int, save: Bool) {
        guard let source, episodes.indices.contains(number - 1) else { return }
        let url = episodes[number - 1].id
        loadingEpisode = true
        request = Task {
            defer { loadingEpisode = false }
            do {
                let runtime = try await session()
                defer { runtime.teardown() }
                let streams = try await runtime.extractStreamUrl(url)
                try Task.checkCancellation()
                guard library.adultMode, let stream = StreamCandidate.preferred(streams, quality: library.downloads.settings.preferredQuality) else {
                    error = "No playable source found."
                    return
                }
                let bytes = SHA256.hash(data: Data((source.id + title.id).utf8))
                let id = -1 - bytes.prefix(4).reduce(0) { $0 * 256 + Int($1) }
                let anime = Anime(id: id, idMal: nil, isAdult: true, title: .init(english: title.name, romaji: nil, native: nil),
                                  coverImage: .init(large: title.image, extraLarge: nil), bannerImage: nil, format: nil,
                                  seasonYear: nil, averageScore: nil, episodes: episodes.count, genres: [], synonyms: [],
                                  nextAiringEpisode: nil, description: nil)
                if save {
                    try library.downloads.enqueue(anime, episode: number, source: stream, incognito: library.incognito)
                    error = "Added to Downloads."
                } else {
                    library.playPrivate(anime, episode: number, sources: streams, selected: stream)
                }
            } catch { if !Task.isCancelled { self.error = "Couldn’t open this episode." } }
        }
    }
}
