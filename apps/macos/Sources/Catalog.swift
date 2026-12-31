import Foundation

struct Anime: Identifiable, Codable, Hashable {
    struct Titles: Codable, Hashable {
        let english: String?
        let romaji: String?
        let native: String?
    }

    struct Cover: Codable, Hashable {
        let large: URL?
        let extraLarge: URL?
    }

    struct Airing: Codable, Hashable {
        let episode: Int
        let airingAt: TimeInterval
    }

    let id: Int
    let idMal: Int?
    let isAdult: Bool?
    let title: Titles
    let coverImage: Cover
    let bannerImage: URL?
    let format: String?
    let seasonYear: Int?
    var season: String? = nil
    var status: String? = nil
    let averageScore: Int?
    let episodes: Int?
    let genres: [String]
    let synonyms: [String]
    let nextAiringEpisode: Airing?
    let description: String?

    static func saved(_ job: SaizenDownloadRecord) -> Anime {
        Anime(id: job.mediaId, idMal: nil, isAdult: job.isAdult,
              title: Titles(english: job.seriesTitle, romaji: nil, native: nil),
              coverImage: Cover(large: job.poster.flatMap(URL.init(string:)), extraLarge: nil),
              bannerImage: nil, format: nil, seasonYear: nil, averageScore: nil, episodes: nil,
              genres: [], synonyms: [], nextAiringEpisode: nil, description: nil)
    }

    var isSourceMaterial: Bool { ["MANGA", "NOVEL", "ONE_SHOT"].contains(format ?? "") }
    func matches(_ other: Anime) -> Bool {
        id == other.id || (idMal != nil && idMal == other.idMal)
    }
    var isRestricted: Bool { isAdult == true || genres.contains { $0.lowercased() == "hentai" } }
    var name: String { title.english ?? title.romaji ?? title.native ?? "Untitled" }
    var aliases: [String] {
        [title.romaji, title.english, title.native].compactMap { $0 } + synonyms
    }

    var episodeCount: Int? {
        guard let upcoming = nextAiringEpisode else { return episodes }
        return max(0, min(episodes ?? upcoming.episode, upcoming.episode - 1))
    }

    func hasNext(after episode: Int) -> Bool {
        episodeCount.map { episode < $0 } ?? false
    }

    var metadata: String {
        let count = episodes.map { $0 == 1 ? "1 episode" : "\($0) episodes" }
        return [seasonYear.map(String.init), genres.first, count ?? format, averageScore.map { "\($0)%" }]
            .compactMap { $0 }.joined(separator: "  ·  ")
    }

    /// Format and year, as in "TV · 2023".
    var shortMetadata: String {
        [format.map(Anime.formatLabel), seasonYear.map(String.init)].compactMap { $0 }.joined(separator: " · ")
    }

    static func formatLabel(_ format: String) -> String {
        switch format {
        case "TV", "OVA", "ONA": format
        case "TV_SHORT": "TV short"
        case "NOVEL": "Light novel"
        default: format.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    var synopsis: String {
        (description ?? "")
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
    }
}

enum Catalog {
    private struct Result<Payload: Decodable>: Decodable { let data: Payload }
    private struct Page<Payload: Decodable>: Decodable { let Page: Payload }

    private struct MediaPage: Decodable {
        let media: [Anime]
        let pageInfo: PageInfo?
        struct PageInfo: Decodable { let hasNextPage: Bool }
    }
    private struct AiringPage: Decodable { let airingSchedules: [AiringSlot] }

    static let fields = """
    id idMal title { english romaji native } coverImage { large extraLarge } bannerImage
    format seasonYear averageScore episodes genres synonyms description(asHtml: false)
    nextAiringEpisode { airingAt episode }
    """

    enum Shelf: String {
        case trending = "TRENDING_DESC"
        case popular = "POPULARITY_DESC"
        case search = "SEARCH_MATCH"
        case top = "SCORE_DESC"
        case seasonal = "SEASONAL"
    }

    static func fetch(_ shelf: Shelf, search: String? = nil) async throws -> [Anime] {
        if shelf == .seasonal {
            var filters = SearchFilters()
            filters.useCurrentSeason()
            filters.sort = "POPULARITY_DESC"
            return try await searchPage(term: "", filters: filters, page: 1).items
        }
        let query = """
        query ($search: String, $sort: [MediaSort]) {
          Page(perPage: 32) {
            media(type: ANIME, isAdult: false, search: $search, sort: $sort) {
              \(fields)
            }
          }
        }
        """
        var variables: [String: Any] = ["sort": [shelf.rawValue]]
        variables["search"] = search
        let page: MediaPage = try await pageRequest(query: query, variables: variables)
        return page.media.filter { !$0.isRestricted }
    }

    static func byID(_ id: Int) async throws -> Anime {
        let query = "query($id:Int){ Page { media(id:$id, type:ANIME, isAdult:false) { \(fields) isAdult } } }"
        let result: MediaPage = try await pageRequest(query: query, variables: ["id": id])
        guard let anime = result.media.first, !anime.isRestricted else { throw URLError(.badServerResponse) }
        return anime
    }

    static func matchingMAL(_ ids: [Int]) async throws -> [Anime] {
        guard !ids.isEmpty else { return [] }
        let query = """
        query($ids:[Int]) {
          Page(perPage:50) {
            media(idMal_in:$ids,type:ANIME,isAdult:false) { \(fields) isAdult }
          }
        }
        """
        let result: MediaPage = try await pageRequest(query: query, variables: ["ids": Array(ids.prefix(50))])
        return result.media.filter { !$0.isRestricted && $0.idMal != nil }
    }

    static func searchPage(term: String, filters: SearchFilters, page: Int) async throws -> (items: [Anime], more: Bool) {
        var variables: [String: Any] = ["page": page]
        var arguments = ["type:ANIME", "isAdult:false"]
        var declarations = ["$page:Int"]
        func add(_ name: String, _ type: String, _ value: Any?) {
            guard let value else { return }
            variables[name] = value
            arguments.append("\(name):$\(name)")
            declarations.append("$\(name):\(type)")
        }
        if !term.isEmpty { add("search", "String", term) }
        if !filters.genres.isEmpty { add("genre_in", "[String]", filters.genres.sorted()) }
        add("seasonYear", "Int", filters.year)
        add("season", "MediaSeason", filters.season)
        add("format", "MediaFormat", filters.format)
        add("status", "MediaStatus", filters.status)
        let sort = term.isEmpty && filters.sort == "SEARCH_MATCH" ? "POPULARITY_DESC" : filters.sort
        add("sort", "[MediaSort]", [sort])
        let query = """
        query(\(declarations.joined(separator: ","))) {
          Page(page:$page,perPage:24) {
            pageInfo { hasNextPage }
            media(\(arguments.joined(separator: ","))) { \(fields) }
          }
        }
        """
        let result: MediaPage = try await pageRequest(query: query, variables: variables)
        return (result.media.filter { !$0.isRestricted }, result.pageInfo?.hasNextPage == true)
    }

    static func schedule(from start: Date, to end: Date) async throws -> [AiringSlot] {
        let query = """
        query ($start: Int, $end: Int, $page: Int) {
          Page(page: $page, perPage: 50) {
            airingSchedules(airingAt_greater: $start, airingAt_lesser: $end, sort: TIME) {
              id episode airingAt media { \(fields) isAdult season status }
            }
          }
        }
        """
        var slots: [AiringSlot] = []
        var page = 1
        while true {
            let data: AiringPage = try await pageRequest(query: query, variables: [
                "start": Int(start.timeIntervalSince1970) - 1, "end": Int(end.timeIntervalSince1970), "page": page
            ])
            slots += data.airingSchedules.filter { $0.media?.isAdult == false && $0.media?.isRestricted == false }
            if data.airingSchedules.count < 50 { return slots }
            page += 1
        }
    }

    private static func pageRequest<T: Decodable>(query: String, variables: [String: Any]) async throws -> T {
        let response: Page<T> = try await request(query: query, variables: variables)
        return response.Page
    }

    static func request<Payload: Decodable>(query: String, variables: [String: Any]) async throws -> Payload {
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Result<Payload>.self, from: data).data
    }
}

struct AiringSlot: Identifiable, Decodable {
    let id: Int
    let episode: Int
    let airingAt: TimeInterval
    let media: Anime?
    var date: Date { Date(timeIntervalSince1970: airingAt) }
}
