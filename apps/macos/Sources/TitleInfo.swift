import SwiftUI

struct Person: Codable, Identifiable {
    struct Name: Codable { let full: String; let native: String? }
    struct Photo: Codable { let large: URL? }
    let id: Int
    let name: Name
    let image: Photo?
    var character = false
    var voiceActor = false
    var role = ""
    var voices: [Person] = []

    enum CodingKeys: CodingKey { case id, name, image }
}

struct TitleInfo: Codable {
    struct Edges<T: Codable>: Codable { let edges: [T] }
    struct Role: Codable {
        let node: Person
        let role: String
        let voiceActors: [Person]?
    }
    struct Relation: Codable {
        let relationType: String
        let node: Anime?
    }
    struct Recommendations: Codable {
        struct Row: Codable { let mediaRecommendation: Anime? }
        let nodes: [Row]
    }
    struct Studio: Codable {
        struct Node: Codable { let name: String }
        let node: Node
    }
    struct Result: Decodable { let Media: TitleInfo }
    let characters: Edges<Role>
    var sourceMaterial: [Anime] { relations.edges.compactMap(\.node).filter { $0.isSourceMaterial && !$0.isRestricted } }
    let staff: Edges<Role>
    let studios: Edges<Studio>
    let relations: Edges<Relation>
    let recommendations: Recommendations
    let source: String?
    let status: String?

    static let storyRelationTypes: Set<String> = [
        "PREQUEL", "SEQUEL", "PARENT", "SIDE_STORY", "SPIN_OFF", "ALTERNATIVE", "SUMMARY"
    ]

    static func load(_ id: Int) async throws -> TitleInfo {
        let person = "id name { full native } image { large }"
        let query = """
        query($id:Int) {
          Media(id:$id,type:ANIME,isAdult:false) {
            status source studios(isMain:true) { edges { node { name } } }
            characters(perPage:25,sort:[ROLE,RELEVANCE,ID]) {
              edges { role node { \(person) } voiceActors(language:JAPANESE) { \(person) } }
            }
            staff(perPage:25,sort:[RELEVANCE,ID]) { edges { role node { \(person) } } }
            relations { edges { relationType node { \(Catalog.fields) season status isAdult } } }
            recommendations(perPage:12) { nodes { mediaRecommendation { \(Catalog.fields) isAdult } } }
          }
        }
        """
        let response: Result = try await Catalog.request(query: query, variables: ["id": id])
        return response.Media
    }

    private struct RelationHopResult: Decodable {
        struct MediaNode: Decodable { let relations: Edges<Relation> }
        let Media: MediaNode
    }

    static func loadRelationsOnly(_ id: Int) async throws -> [Relation] {
        let query = """
        query($id:Int) {
          Media(id:$id,type:ANIME,isAdult:false) {
            relations { edges { relationType node { \(Catalog.fields) season status isAdult } } }
          }
        }
        """
        let response: RelationHopResult = try await Catalog.request(query: query, variables: ["id": id])
        return response.Media.relations.edges
    }

    private static func seasonOrder(_ season: String?) -> Int {
        switch season?.uppercased() {
        case "WINTER": 1
        case "SPRING": 2
        case "SUMMER": 3
        case "FALL": 4
        default: 5
        }
    }

    static func releaseOrdered(_ items: [Anime]) -> [Anime] {
        items.sorted { lhs, rhs in
            let ly = lhs.seasonYear ?? 9999
            let ry = rhs.seasonYear ?? 9999
            if ly != ry { return ly < ry }
            let ls = seasonOrder(lhs.season)
            let rs = seasonOrder(rhs.season)
            if ls != rs { return ls < rs }
            return lhs.id < rhs.id
        }
    }

    /// Walks story relations across the whole franchise (bounded BFS) and orders by release date.
    static func loadFranchise(
        root: Anime,
        seedEdges: [Relation],
        maxNodes: Int = 24,
        maxDepth: Int = 4,
        fetchRelations: ((Int) async throws -> [Relation])? = nil
    ) async -> [Anime] {
        let loader = fetchRelations ?? { id in try await loadRelationsOnly(id) }
        var discovered: [Int: Anime] = [root.id: root]
        var expanded: Set<Int> = [root.id]
        var frontier: [(id: Int, depth: Int)] = []

        func ingest(_ edges: [Relation], nextDepth: Int) {
            for edge in edges where storyRelationTypes.contains(edge.relationType) {
                guard let node = edge.node, !node.isRestricted, !node.isSourceMaterial else { continue }
                if discovered[node.id] == nil {
                    guard discovered.count < maxNodes else { continue }
                    discovered[node.id] = node
                    if nextDepth <= maxDepth {
                        frontier.append((node.id, nextDepth))
                    }
                }
            }
        }

        ingest(seedEdges, nextDepth: 1)

        var cursor = 0
        while cursor < frontier.count && discovered.count < maxNodes {
            let current = frontier[cursor]
            cursor += 1
            guard !expanded.contains(current.id), current.depth < maxDepth else { continue }
            expanded.insert(current.id)
            if Task.isCancelled { break }
            if let edges = try? await loader(current.id) {
                ingest(edges, nextDepth: current.depth + 1)
            }
        }

        return releaseOrdered(Array(discovered.values))
    }

    func people(_ group: String) -> [Person] {
        var seen: Set<Int> = []
        let rows = group == "Staff" ? staff.edges : characters.edges
        return rows.flatMap { row -> [Person] in
            let people = group == "Voice actors" ? row.voiceActors ?? [] : [row.node]
            return people.compactMap { item in
                guard seen.insert(item.id).inserted else { return nil }
                var person = item
                person.character = group == "Characters"
                person.voiceActor = group == "Voice actors"
                person.role = group == "Voice actors" ? row.node.name.full : row.role.capitalized
                if person.character {
                    person.voices = (row.voiceActors ?? []).map { actor in
                        var voice = actor
                        voice.voiceActor = true
                        voice.role = row.node.name.full
                        return voice
                    }
                }
                return person
            }
        }
    }

    func watchOrder(_ anime: Anime) -> [Anime] {
        let story = relations.edges.filter { Self.storyRelationTypes.contains($0.relationType) }
        var seen: Set<Int> = []
        let titles = story.compactMap(\.node).filter { !$0.isRestricted && !$0.isSourceMaterial }
        return Self.releaseOrdered((titles + [anime]).filter { seen.insert($0.id).inserted })
    }
}

struct TitleDetailCache: Codable {
    var info: TitleInfo?
    var episodeInfo: EpisodeInfo?
    var franchise: [Anime]
    var themes: ThemeNames.Themes?

    static var defaultDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Saizen/offline-details", isDirectory: true)
    }

    static func load(id: Int, dir: URL = defaultDir) -> TitleDetailCache? {
        guard id > 0 else { return nil }
        let url = dir.appendingPathComponent("\(id).json")
        guard let data = try? Data(contentsOf: url), data.count <= 2_000_000 else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    func save(id: Int, dir: URL = defaultDir) {
        guard id > 0 else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(id).json")
        if let data = try? JSONEncoder().encode(self), data.count <= 2_000_000 {
            try? data.write(to: url, options: .atomic)
        }
    }
}

struct EpisodeInfo: Codable {
    struct Episode: Codable {
        let title: [String: String]?
        let image: URL?
        let overview: String?
        let runtime: Int?
        var name: String? { title?["en"] ?? title?["x-jat"] ?? title?["ja"] }
    }

    let episodes: [String: Episode]
    let episodeCount: Int?

    static func load(_ id: Int) async -> EpisodeInfo? {
        guard let url = URL(string: "https://api.ani.zip/mappings?anilist_id=\(id)"),
              let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}

struct ThemeNames: Decodable {
    struct Themes: Codable, Equatable { let openings: [String]; let endings: [String] }
    let data: Themes

    private struct AnimeThemesResponse: Decodable {
        struct Show: Decodable {
            struct Theme: Decodable {
                struct Song: Decodable {
                    struct Artist: Decodable { let name: String }
                    let title: String?
                    let artists: [Artist]?
                }
                let type: String?
                let slug: String?
                let sequence: Int?
                let song: Song?
            }
            let animethemes: [Theme]?
        }
        let anime: [Show]?
    }

    static func parseAnimeThemes(_ data: Data) -> Themes? {
        guard let decoded = try? JSONDecoder().decode(AnimeThemesResponse.self, from: data),
              let themes = decoded.anime?.first?.animethemes, !themes.isEmpty else { return nil }
        var openings: [String] = []
        var endings: [String] = []
        for item in themes {
            guard let title = item.song?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { continue }
            let artists = (item.song?.artists ?? []).map(\.name).filter { !$0.isEmpty }
            let prefix = item.slug ?? ((item.type ?? "").uppercased() + (item.sequence.map(String.init) ?? ""))
            let songPart = artists.isEmpty ? title : "\(title) — \(artists.joined(separator: ", "))"
            let formatted = prefix.isEmpty ? songPart : "\(prefix): \(songPart)"
            if item.type?.uppercased() == "ED" || prefix.uppercased().hasPrefix("ED") {
                if !endings.contains(formatted) { endings.append(formatted) }
            } else {
                if !openings.contains(formatted) { openings.append(formatted) }
            }
        }
        guard !openings.isEmpty || !endings.isEmpty else { return nil }
        return Themes(openings: openings, endings: endings)
    }

    static func load(anilistId: Int? = nil, malId: Int?) async -> Themes? {
        if let anilistId, anilistId > 0,
           let url = URL(string: "https://api.animethemes.moe/anime?filter[has]=resources&filter[site]=AniList&filter[external_id]=\(anilistId)&include=animethemes.song.artists") {
            var request = URLRequest(url: url, timeoutInterval: 8)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200,
               let parsed = parseAnimeThemes(data) {
                return parsed
            }
        }
        guard let malId, let url = URL(string: "https://api.tenrai.org/v1/anime/\(malId)/themes"),
              let result: ThemeNames = try? await Fallback.fetch(url) else { return nil }
        return result.data
    }
}

struct SourceMaterial: View {
    struct FuzzyDate: Decodable {
        let year: Int?
        let month: Int?
        let day: Int?
        var formatted: String? {
            guard let year else { return nil }
            guard let month else { return String(year) }
            let months = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            let monthName = (1...12).contains(month) ? months[month] : String(month)
            if let day { return "\(monthName) \(day), \(year)" }
            return "\(monthName) \(year)"
        }
    }

    struct Response: Decodable {
        struct Media: Decodable {
            let chapters: Int?
            let volumes: Int?
            let status: String?
            let averageScore: Int?
            let genres: [String]?
            let synonyms: [String]?
            let description: String?
            let siteUrl: URL?
            let startDate: FuzzyDate?
            let endDate: FuzzyDate?
            let staff: TitleInfo.Edges<TitleInfo.Role>
            let relations: TitleInfo.Edges<TitleInfo.Relation>
        }
        let Media: Media
    }

    let library: Library
    let anime: Anime
    @State private var material: Response.Media?
    @State private var failed = false
    @State private var reload = 0

    private var facts: [(String, String)] {
        var rows: [(String, String)] = []
        if let format = anime.format { rows.append(("Format", Anime.formatLabel(format))) }
        if let status = material?.status { rows.append(("Status", status.replacingOccurrences(of: "_", with: " ").capitalized)) }
        if let chapters = material?.chapters { rows.append(("Chapters", String(chapters))) }
        if let volumes = material?.volumes { rows.append(("Volumes", String(volumes))) }
        if let score = material?.averageScore ?? anime.averageScore { rows.append(("Score", "\(score)%")) }
        let start = material?.startDate?.formatted
        let end = material?.endDate?.formatted
        if let start {
            rows.append(("Published", end.map { "\(start) – \($0)" } ?? start))
        }
        let genres = (material?.genres?.isEmpty == false ? material?.genres : nil) ?? (anime.genres.isEmpty ? nil : anime.genres)
        if let genres, !genres.isEmpty { rows.append(("Genres", genres.joined(separator: ", "))) }
        if let native = anime.title.native, native != anime.name { rows.append(("Native title", native)) }
        if let synonyms = material?.synonyms, !synonyms.isEmpty {
            rows.append(("Also known as", synonyms.prefix(3).joined(separator: ", ")))
        }
        return rows
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 24) {
                    Artwork(url: anime.coverImage.extraLarge ?? anime.coverImage.large)
                        .frame(width: 155, height: 225).clipShape(RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 14) {
                        Text(anime.name).font(.heading(30)).fixedSize(horizontal: false, vertical: true)
                        Text([anime.format.map(Anime.formatLabel), material?.chapters.map { "\($0) chapters" },
                              material?.volumes.map { "\($0) volumes" }].compactMap { $0 }.joined(separator: " · "))
                            .foregroundStyle(.secondary)
                        let bodyText = (material?.description ?? anime.synopsis)
                            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
                            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !bodyText.isEmpty {
                            Text(bodyText).lineSpacing(4).textSelection(.enabled)
                        }
                        if let siteUrl = material?.siteUrl {
                            Link("Open on AniList", destination: siteUrl)
                                .font(.ui(13, .medium))
                        }
                    }
                }
                if !facts.isEmpty {
                    SectionHeader(title: "Information")
                    GroupedSection {
                        ForEach(facts, id: \.0) { FactRow(label: $0.0, value: $0.1) }
                    }
                    .frame(maxWidth: 560)
                }
                if let material {
                    if !material.staff.edges.isEmpty {
                        Text("Creators").font(.sectionTitle)
                        ForEach(material.staff.edges, id: \.node.id) { credit in
                            Button { library.openPerson(credit.node) } label: {
                                Label("\(credit.node.name.full) · \(credit.role)", systemImage: "person")
                            }.buttonStyle(PressFeedback())
                        }
                    }
                    let related = material.relations.edges.compactMap(\.node).filter { !$0.isRestricted }
                    if !related.isEmpty {
                        Text("Related titles").font(.sectionTitle)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 142))]) {
                            ForEach(related) { title in
                                Poster(anime: title) { library.open(title) }
                            }
                        }
                    }
                } else if failed {
                    Failure(message: "Couldn’t load this title.") { reload += 1 }
                } else { ProgressView() }
            }
            .padding(32).frame(maxWidth: 900, alignment: .leading)
        }
        .padding(.top, 80).frame(maxWidth: .infinity, alignment: .top).background(Color.cinema)
        .task(id: reload) {
            let query = """
            query($id:Int) { Media(id:$id,type:MANGA,isAdult:false) {
                chapters volumes status averageScore genres synonyms description(asHtml: false) siteUrl
                startDate { year month day } endDate { year month day }
                staff(perPage:25) { edges { role node { id name { full native } image { large } } } }
                relations { edges { relationType node { \(Catalog.fields) isAdult } } }
            } }
            """
            do {
                let response: Response = try await Catalog.request(query: query, variables: ["id": anime.id])
                material = response.Media
            } catch { failed = true }
        }
    }
}
