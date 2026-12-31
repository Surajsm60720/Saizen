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
            if AdultBrowser.blocks(name) || AdultBrowser.blocks(url.removingPercentEncoding ?? url) { return nil }
            image = ((row["image"] ?? row["poster"] ?? row["cover"]) as? String).flatMap(URL.init(string:))
        }
    }

    /// Sexual content about minors is never listed, searched or shown, whatever a source sends.
    nonisolated static func blocks(_ text: String) -> Bool {
        text.range(of: #"(?<![a-z0-9])(loli[a-z]*|shota[a-z]*|shoutacon|toddler[a-z]*|(pre-?)?teen[a-z]*|under-?aged?|minors?|child(?!hood)[a-z]*|kid(s|do[a-z]*)?|kindergart[a-z]*|elementary|middle[\s_-]*school[a-z]*|(little|young)[\s_-]+(girl|boy)s?|school[\s_-]*(girl|boy|kid)s?|j[kcs]|joshi[\s_-]*(kou|chuu|shou)[a-z]*)(?![a-z0-9])|ロリ|ショタ|幼女|幼児|児童|小学生|中学生|女子高生|女子校生"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    let library: Library
    @AppStorage("adultPrimary") private var selection = ""
    @State private var query = ""
    @State private var selectedTags: Set<String> = []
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
        VStack(alignment: .leading, spacing: 16) {
            header
            if source == nil {
                EmptyState(symbol: "flame", title: "Choose a source", message: "Install and turn on an adult source to browse.") {
                    Button("Adult modules") { library.navigate(.adultModules) }.buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxHeight: .infinity)
            } else if let title {
                titlePage(title)
            } else {
                browse
            }
        }
        .padding(.top, 96)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.cinema)
        .task(id: [source?.id ?? "", query, selectedTags.sorted().joined(separator: ","), title?.id ?? "", String(reload)]) { await load() }
        .onChange(of: source?.id) {
            // Titles and tags belong to the source they came from.
            titleBack()
            sections = []
            genres = []
            selectedTags = []
            query = ""
        }
        .onDisappear { request?.cancel() }
        .onExitCommand { if title != nil { titleBack() } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if title == nil {
                Text("Adult").font(.ui(28, .bold)).accessibilityAddTraits(.isHeader)
            } else {
                Button { titleBack() } label: {
                    Label("Results", systemImage: "chevron.left").font(.ui(14, .semibold))
                }
                .buttonStyle(PressFeedback())
                .help("Back to results (Esc)")
            }
            Spacer()
            if loading || loadingEpisode { ProgressView().controlSize(.small).accessibilityLabel("Loading") }
            if let source, modules.count > 1 {
                Menu {
                    ForEach(modules, id: \.id) { module in
                        Button { selection = module.id; titleBack() } label: {
                            if module.id == source.id { Label(module.name, systemImage: "checkmark") } else { Text(module.name) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(source.name).lineLimit(1)
                        Image(systemName: "chevron.down").font(.ui(10, .bold))
                    }
                    .font(.ui(13, .medium)).padding(.horizontal, 13).frame(height: 30)
                    .background(Color.cell, in: Capsule())
                }
                .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
                .accessibilityLabel("Source, \(source.name)")
            } else if let source {
                Text(source.name).font(.ui(13)).foregroundStyle(Color.text2)
            }
            Button("Adult modules", systemImage: "shippingbox") { library.navigate(.adultModules) }
                .labelStyle(.iconOnly).buttonStyle(RoundIconButtonStyle(size: 36)).help("Adult modules")
            Button("Refresh", systemImage: "arrow.clockwise") { reload += 1 }
                .labelStyle(.iconOnly).buttonStyle(RoundIconButtonStyle(size: 36)).help("Refresh")
                .disabled(source == nil)
        }
        .padding(.horizontal, Metrics.margin)
    }

    @ViewBuilder private var browse: some View {
        VStack(alignment: .leading, spacing: 12) {
            SearchField(prompt: "Title or keyword", text: $query).frame(maxWidth: 560)
            if !genres.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(genres, id: \.self) { genre in
                            let on = selectedTags.contains(genre)
                            Chip(title: genre, selected: on) {
                                if on { selectedTags.remove(genre) } else { selectedTags.insert(genre) }
                            }
                        }
                        if !selectedTags.isEmpty {
                            Button("Clear tags") { selectedTags = [] }
                                .buttonStyle(PressFeedback()).font(.ui(13)).foregroundStyle(Color.text2)
                                .padding(.leading, 4)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .accessibilityLabel("Tags")
            }
        }
        .padding(.horizontal, Metrics.margin)
        if !loading, !error.isEmpty, sections.contains(where: { !$0.1.isEmpty }) {
            Text(error).font(.ui(13)).foregroundStyle(Color.text2).padding(.horizontal, Metrics.margin)
        }
        if loading && sections.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel("Loading")
        } else if !error.isEmpty && sections.allSatisfy({ $0.1.isEmpty }) {
            EmptyState(symbol: query.isEmpty ? "exclamationmark.triangle" : "magnifyingglass", title: error,
                       message: query.isEmpty ? "Check your connection or choose another source." : nil) {
                if query.isEmpty { Button("Try again") { reload += 1 }.buttonStyle(SecondaryButtonStyle()) }
            }
            .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(sections.indices, id: \.self) { i in
                        SectionHeader(title: sections[i].0, accessory: sections[i].1.isEmpty ? nil : String(sections[i].1.count))
                            .padding(.top, i == 0 ? 4 : 18)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 180), spacing: 16, alignment: .top)], spacing: 22) {
                            ForEach(sections[i].1) { hit in card(hit) }
                        }
                    }
                }
                .padding(.horizontal, Metrics.margin).padding(.bottom, 32)
            }
        }
    }

    private func card(_ hit: Title) -> some View {
        Button { title = hit } label: {
            VStack(alignment: .leading, spacing: 7) {
                Artwork(url: hit.image)
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous).stroke(.white.opacity(0.06))
                    }
                Text(hit.name).font(.ui(13, .medium)).lineLimit(2, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .help(hit.name)
        .accessibilityLabel(hit.name)
    }

    private func titlePage(_ title: Title) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .bottom, spacing: 20) {
                    Artwork(url: title.image)
                        .frame(width: 150, height: 225)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title.name).font(.heading(28)).lineLimit(3).textSelection(.enabled)
                        Text([source?.name, episodes.isEmpty ? nil : (episodes.count == 1 ? "1 episode" : "\(episodes.count) episodes")]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.ui(14)).foregroundStyle(Color.text2)
                        Button { resolve(title, number: 1, save: false) } label: {
                            Label("Play episode 1", systemImage: "play.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(episodes.isEmpty || loadingEpisode)
                        .keyboardShortcut(.return, modifiers: .command)
                        .padding(.top, 8)
                    }
                }
                if !error.isEmpty {
                    Text(error).font(.ui(13)).foregroundStyle(Color.text2)
                }
                if loading && episodes.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
                } else if !episodes.isEmpty {
                    SectionHeader(title: "Episodes", accessory: String(episodes.count))
                    GroupedSection {
                        ForEach(episodes.indices, id: \.self) { index in
                            GroupedRow(title: "Episode \(index + 1)") {
                                Button { resolve(title, number: index + 1, save: true) } label: {
                                    Image(systemName: "arrow.down.circle")
                                }
                                .buttonStyle(RoundIconButtonStyle(size: 34))
                                .accessibilityLabel("Save episode \(index + 1)").help("Save")
                                Button { resolve(title, number: index + 1, save: false) } label: {
                                    Image(systemName: "play.fill").font(.ui(13))
                                }
                                .buttonStyle(RoundIconButtonStyle(size: 34))
                                .accessibilityLabel("Play episode \(index + 1)").help("Play")
                            }
                        }
                    }
                    .disabled(loadingEpisode)
                }
            }
            .frame(maxWidth: Metrics.readable, alignment: .leading)
            .padding(.horizontal, Metrics.margin).padding(.top, 8).padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
    }

    private func titleBack() {
        request?.cancel()
        request = nil
        loadingEpisode = false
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

    nonisolated static func combineTagResults(_ lists: [[Title]]) -> [Title] {
        guard let first = lists.first else { return [] }
        guard lists.count > 1 else { return first }
        let restSets = lists.dropFirst().map { Set($0.map(\.id)) }
        let intersection = first.filter { item in restSets.allSatisfy { $0.contains(item.id) } }
        return intersection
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
            } else if !query.isEmpty || !selectedTags.isEmpty {
                let terms = ([query.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }
                             + selectedTags.sorted()).filter { !Self.blocks($0) }
                var combined: [Title] = []
                if !terms.isEmpty {
                    var sets: [[Title]] = []
                    for term in terms {
                        try Task.checkCancellation()
                        sets.append(unique(try await runtime.searchResults(term)))
                    }
                    combined = Self.combineTagResults(sets)
                }
                try Task.checkCancellation()
                let heading = selectedTags.isEmpty ? "Results" : selectedTags.sorted().joined(separator: " + ")
                sections = [(heading, combined)]
                if combined.isEmpty { error = "No matches. Try another title or fewer tags." }
            } else {
                let rows = try await runtime.getHomeSections()
                let tags = try await runtime.getGenres()
                try Task.checkCancellation()
                genres = Array(Set(tags.compactMap { $0["name"] as? String }.filter { !Self.blocks($0) })).sorted()
                sections = rows.compactMap { row in
                    guard let items = row["items"] as? [[String: Any]], !Self.blocks(row["title"] as? String ?? "") else { return nil }
                    return (row["title"] as? String ?? "Browse", unique(items))
                }
                if sections.isEmpty { error = "Nothing to show from this source. Search for a title." }
            }
        } catch {
            guard !Task.isCancelled else { return }
            if title == nil, !query.isEmpty { sections = [] }
            self.error = "Couldn’t load this source. Try again."
        }
    }

    private func resolve(_ title: Title, number: Int, save: Bool) {
        guard let source, episodes.indices.contains(number - 1) else { return }
        let url = episodes[number - 1].id
        request?.cancel()
        loadingEpisode = true
        request = Task {
            // A cancelled request must not unlock the buttons for the one that replaced it.
            defer { if !Task.isCancelled { loadingEpisode = false } }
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
                    library.downloads.notice = "Episode \(number) added to Downloads"
                } else {
                    library.playPrivate(anime, episode: number, sources: streams, selected: stream)
                }
            } catch { if !Task.isCancelled { self.error = "Couldn’t open this episode." } }
        }
    }
}
