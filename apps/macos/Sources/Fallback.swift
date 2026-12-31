import Foundation

enum Fallback {
    private struct Response: Decodable {
        struct Pagination: Decodable { let has_next_page: Bool }
        let data: [Entry]
        let pagination: Pagination?
    }

    private struct Entry: Decodable {
        struct Genre: Decodable { let name: String }
        struct Images: Decodable {
            struct Picture: Decodable { let large_image_url: URL?; let image_url: URL? }
            let jpg: Picture?
        }
        let mal_id: Int
        let title: String
        let title_english: String?
        let title_japanese: String?
        let title_synonyms: [String]?
        let episodes: Int?
        let year: Int?
        let season: String?
        let score: Double?
        let type: String?
        let rating: String?
        let synopsis: String?
        let genres: [Genre]
        let explicit_genres: [Genre]?
        let images: Images
        let status: String?

        var anime: Anime? {
            guard mal_id > 0, rating != "Rx - Hentai", explicit_genres?.isEmpty != false,
                  !genres.contains(where: { $0.name == "Hentai" }) else { return nil }
            // Keep MAL-only IDs distinct from AniList IDs until a verified mapping is available.
            return Anime(id: -mal_id, idMal: mal_id, isAdult: false,
                         title: .init(english: title_english, romaji: title, native: title_japanese),
                         coverImage: .init(large: images.jpg?.image_url, extraLarge: images.jpg?.large_image_url),
                         bannerImage: nil, format: type, seasonYear: year, season: season?.uppercased(),
                         status: Anime.normalizeMALStatus(status),
                         averageScore: score.map { Int($0 * 10) },
                         episodes: episodes, genres: genres.map(\.name), synonyms: title_synonyms ?? [],
                         nextAiringEpisode: nil, description: synopsis)
        }
    }

    static func decodeResponse(_ data: Data) throws -> (items: [Anime], more: Bool) {
        let result = try JSONDecoder().decode(Response.self, from: data)
        return (result.data.compactMap(\.anime), result.pagination?.has_next_page == true)
    }

    static func matchesClientFilters(_ anime: Anime, filters: SearchFilters) -> Bool {
        let seasonOK = filters.season == nil || anime.season?.uppercased() == filters.season?.uppercased()
        let genresOK = filters.genres.isSubset(of: Set(anime.genres))
        return seasonOK && genresOK
    }

    static func search(
        _ term: String,
        filters: SearchFilters,
        page: Int,
        perPage: Int = 24,
        fetchPage: ((Int) async throws -> (items: [Anime], hasNext: Bool))? = nil
    ) async throws -> (items: [Anime], more: Bool) {
        let loader: (Int) async throws -> (items: [Anime], hasNext: Bool) = fetchPage ?? { upstreamPage in
            var parts = URLComponents(string: "https://api.tenrai.org/v1/anime")!
            var items = [URLQueryItem(name: "sfw", value: "true"), URLQueryItem(name: "page", value: String(upstreamPage))]
            if !term.isEmpty { items.append(URLQueryItem(name: "q", value: term)) }
            if let format = filters.format {
                items.append(URLQueryItem(name: "type", value: format == "TV_SHORT" ? "tv" : format.lowercased()))
            }
            if let status = filters.status {
                let names = ["FINISHED": "complete", "RELEASING": "airing", "NOT_YET_RELEASED": "upcoming"]
                if let value = names[status] { items.append(URLQueryItem(name: "status", value: value)) }
            }
            if let year = filters.year {
                items.append(URLQueryItem(name: "start_date", value: "\(year)-01-01"))
                items.append(URLQueryItem(name: "end_date", value: "\(year)-12-31"))
            }
            let order = ["SCORE_DESC": "score", "START_DATE_DESC": "start_date", "START_DATE": "start_date",
                         "TITLE_ROMAJI": "title", "TITLE_ENGLISH": "title"][filters.sort]
            if term.isEmpty || order != nil {
                items.append(URLQueryItem(name: "order_by", value: order ?? "popularity"))
                items.append(URLQueryItem(name: "sort", value: filters.sort.hasSuffix("_DESC") ? "desc" : "asc"))
            }
            parts.queryItems = items
            guard let url = parts.url else { throw URLError(.badURL) }
            let result: Response = try await fetch(url)
            return (result.data.compactMap(\.anime), result.pagination?.has_next_page == true)
        }

        let needsClientFilter = filters.season != nil || !filters.genres.isEmpty
        if !needsClientFilter {
            let raw = try await loader(page)
            return (raw.items, raw.hasNext)
        }

        // Apply season and genre filters across upstream pages before slicing into pages.
        let safePage = max(1, page)
        let targetStart = (safePage - 1) * perPage
        let targetCount = targetStart + perPage + 1
        let maxUpstreamPages = min(15, max(5, safePage * 3))
        var filtered: [Anime] = []
        var seen = Set<Int>()
        var upstream = 1
        var upstreamHasNext = true

        while filtered.count < targetCount && upstreamHasNext && upstream <= maxUpstreamPages {
            try Task.checkCancellation()
            let raw = try await loader(upstream)
            for item in raw.items where matchesClientFilters(item, filters: filters) {
                if seen.insert(item.id).inserted { filtered.append(item) }
            }
            upstreamHasNext = raw.hasNext
            upstream += 1
        }

        guard targetStart < filtered.count else { return ([], false) }
        let end = min(filtered.count, targetStart + perPage)
        let slice = Array(filtered[targetStart..<end])
        let more = filtered.count > end || (upstreamHasNext && upstream <= maxUpstreamPages)
        return (slice, more)
    }

    static func fetch<T: Decodable>(_ url: URL) async throws -> T {
        let backup = url.absoluteString.replacingOccurrences(of: "https://api.tenrai.org/v1/", with: "https://api.jikan.moe/v4/")
        for source in [url, URL(string: backup)].compactMap({ $0 }) {
            try Task.checkCancellation()
            guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: source, timeoutInterval: 8)),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
            if let result = try? JSONDecoder().decode(T.self, from: data) { return result }
        }
        throw URLError(.badServerResponse)
    }
}
