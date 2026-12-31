import SwiftUI

struct Person: Decodable, Identifiable {
    struct Name: Decodable { let full: String; let native: String? }
    struct Photo: Decodable { let large: URL? }
    let id: Int
    let name: Name
    let image: Photo?
    var character = false
    var voiceActor = false
    var role = ""
    var voices: [Person] = []

    enum CodingKeys: CodingKey { case id, name, image }
}

struct TitleInfo: Decodable {
    struct Edges<T: Decodable>: Decodable { let edges: [T] }
    struct Role: Decodable {
        let node: Person
        let role: String
        let voiceActors: [Person]?
    }
    struct Relation: Decodable {
        let relationType: String
        let node: Anime?
    }
    struct Recommendations: Decodable {
        struct Row: Decodable { let mediaRecommendation: Anime? }
        let nodes: [Row]
    }
    struct Studio: Decodable {
        struct Node: Decodable { let name: String }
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
            relations { edges { relationType node { \(Catalog.fields) isAdult } } }
            recommendations(perPage:12) { nodes { mediaRecommendation { \(Catalog.fields) isAdult } } }
          }
        }
        """
        let response: Result = try await Catalog.request(query: query, variables: ["id": id])
        return response.Media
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
        let story = relations.edges.filter { ["PREQUEL", "SEQUEL", "PARENT", "SIDE_STORY", "SPIN_OFF", "ALTERNATIVE", "SUMMARY"].contains($0.relationType) }
        var seen: Set<Int> = []
        let titles = story.compactMap(\.node).filter { !$0.isRestricted && !$0.isSourceMaterial }
        return (titles + [anime]).filter { seen.insert($0.id).inserted }
            .sorted { ($0.seasonYear ?? 9999) < ($1.seasonYear ?? 9999) }
    }
}

struct EpisodeInfo: Decodable {
    struct Episode: Decodable {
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
    struct Themes: Decodable { let openings: [String]; let endings: [String] }
    let data: Themes

    static func load(_ id: Int?) async -> Themes? {
        guard let id, let url = URL(string: "https://api.tenrai.org/v1/anime/\(id)/themes"),
              let result: ThemeNames = try? await Fallback.fetch(url) else { return nil }
        return result.data
    }
}

struct SourceMaterial: View {
    struct Response: Decodable {
        struct Media: Decodable {
            let chapters: Int?
            let volumes: Int?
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 24) {
                    Artwork(url: anime.coverImage.extraLarge ?? anime.coverImage.large)
                        .frame(width: 155, height: 225).clipShape(RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 14) {
                        Text(anime.name).font(.heading(30)).fixedSize(horizontal: false, vertical: true)
                        Text([anime.format, material?.chapters.map { "\($0) chapters" },
                              material?.volumes.map { "\($0) volumes" }].compactMap { $0 }.joined(separator: " · "))
                            .foregroundStyle(.secondary)
                        Text(anime.synopsis).lineSpacing(4)
                    }
                }
                if let material {
                    Text("Creators").font(.sectionTitle)
                    ForEach(material.staff.edges, id: \.node.id) { credit in
                        Button { library.openPerson(credit.node) } label: {
                            Label("\(credit.node.name.full) · \(credit.role)", systemImage: "person")
                        }.buttonStyle(PressFeedback())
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
                chapters volumes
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
