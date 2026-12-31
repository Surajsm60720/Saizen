import SwiftUI
import AuthenticationServices

enum ListStatus: String, CaseIterable, Codable {
    case current = "CURRENT", planning = "PLANNING", completed = "COMPLETED"
    case paused = "PAUSED", dropped = "DROPPED", repeating = "REPEATING"

    var label: String {
        switch self {
        case .current: "Watching"
        case .planning: "Plan to watch"
        case .completed: "Completed"
        case .paused: "On hold"
        case .dropped: "Dropped"
        case .repeating: "Rewatching"
        }
    }

    var mal: String {
        switch self {
        case .current, .repeating: "watching"
        case .planning: "plan_to_watch"
        case .completed: "completed"
        case .paused: "on_hold"
        case .dropped: "dropped"
        }
    }
}

struct ListEntry: Codable, Equatable {
    var status: ListStatus = .current
    var progress = 0
    var score = 0
    var rewatches = 0
}

@MainActor
@Observable
final class Trackers {
    private struct AniList: Decodable {
        struct User: Decodable { let id: Int }
        struct Group: Decodable { let entries: [Row] }
        struct Row: Decodable {
            let id: Int
            let status: ListStatus
            let progress: Int
            let score: Double
            let media: Anime
            let `repeat`: Int
        }
        struct Collection: Decodable { let lists: [Group] }
        let Viewer: User?
        let MediaListCollection: Collection?
    }

    struct MAL: Decodable {
        struct Row: Decodable {
            struct Node: Decodable {
                struct Picture: Decodable { let medium: URL?; let large: URL? }
                let id: Int
                let title: String
                let main_picture: Picture?
                let num_episodes: Int?
                let nsfw: String?
                let status: String?
                var anime: Anime? {
                    guard id > 0, nsfw == "white" else { return nil }
                    return Anime(id: -id, idMal: id, isAdult: false,
                                 title: .init(english: nil, romaji: title, native: nil),
                                 coverImage: .init(large: main_picture?.medium, extraLarge: main_picture?.large),
                                 bannerImage: nil, format: nil, seasonYear: nil,
                                 status: Anime.normalizeMALStatus(status),
                                 averageScore: nil,
                                 episodes: num_episodes.flatMap { $0 > 0 ? $0 : nil }, genres: [], synonyms: [],
                                 nextAiringEpisode: nil, description: nil)
                }
            }
            struct Status: Decodable {
                let status: String
                let num_episodes_watched: Int
                let score: Int?
                let num_times_rewatched: Int?
                let is_rewatching: Bool?
            }
            let node: Node
            let list_status: Status
        }
        struct Paging: Decodable { let next: String? }
        let data: [Row]
        let paging: Paging
    }

    private struct Pending: Codable {
        let anime: Anime
        let episode: Int
        var providers: Set<Provider>
    }

    struct TokenStore {
        var read: (Provider) -> AccountToken?
        var delete: (Provider) -> Void

        static let live = TokenStore(
            read: { AccountToken.read($0) },
            delete: { SaizenKeychain.delete(account: $0.account) }
        )
    }

    private let tokenStore: TokenStore
    private let defaults: UserDefaults?
    private(set) var signedIn: Set<Provider>
    private(set) var loadedProviders: Set<Provider> = []
    private var aniWatching: [Anime] = []
    private var malWatching: [Anime] = []
    private var aniAllMedia: [Anime] = []
    private var malAllMedia: [Anime] = []
    var onLoaded: (() -> Void)?
    var hasLoadedAllSignedIn: Bool {
        !signedIn.isEmpty && signedIn.isSubset(of: loadedProviders)
    }
    var watching: [Anime] {
        let ids = Set(aniWatching.compactMap(\.idMal))
        return aniWatching + malWatching.filter { !ids.contains($0.idMal ?? 0) }
    }
    var allMedia: [Anime] {
        let ids = Set(aniAllMedia.compactMap(\.idMal))
        return aniAllMedia + malAllMedia.filter { !ids.contains($0.idMal ?? 0) }
    }
    var keptMedia: [Anime] {
        allMedia.filter { anime in
            !anime.isRestricted && entry(anime)?.status != .dropped
        }
    }
    var allAniListIDs: Set<Int> { Set(aniEntries.keys.filter { $0 > 0 }) }
    var allMalIDs: Set<Int> {
        var out = Set(malEntries.keys.filter { $0 > 0 })
        for anime in aniAllMedia { if let mal = anime.idMal, mal > 0 { out.insert(mal) } }
        return out
    }

    static func deriveTopGenres(from media: [Anime], limit: Int = 3) -> [String] {
        var counts: [String: Int] = [:]
        for item in media where !item.isRestricted {
            for genre in item.genres where genre.caseInsensitiveCompare("Hentai") != .orderedSame {
                counts[genre, default: 0] += 1
            }
        }
        return counts
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .map(\.key)
    }
    private var aniEntries: [Int: ListEntry] = [:]
    private var entryIDs: [Int: Int] = [:]
    private var malEntries: [Int: ListEntry] = [:]
    private var pending: [Pending] = []
    private(set) var busy = false
    private(set) var message = ""
    var connected: Bool { !signedIn.isEmpty }
    func canEdit(_ anime: Anime) -> Bool {
        (anime.id > 0 && signedIn.contains(.aniList)) || (anime.idMal != nil && signedIn.contains(.mal))
    }

    init(
        signedIn: Set<Provider>? = nil,
        loadedProviders: Set<Provider> = [],
        tokenStore: TokenStore = .live,
        defaults: UserDefaults? = .standard
    ) {
        self.tokenStore = tokenStore
        self.defaults = defaults
        self.signedIn = signedIn ?? Set(Provider.allCases.filter { tokenStore.read($0) != nil })
        self.loadedProviders = loadedProviders
        if let data = defaults?.data(forKey: "pendingTrackerUpdates") {
            pending = (try? JSONDecoder().decode([Pending].self, from: data)) ?? []
        }
    }

    func entry(_ anime: Anime) -> ListEntry? {
        aniEntries[anime.id] ?? anime.idMal.flatMap { malEntries[$0] }
    }

    func contains(_ anime: Anime) -> Bool { entry(anime) != nil }

    func activeProgress(_ anime: Anime) -> Int {
        let rows = [aniEntries[anime.id], anime.idMal.flatMap { malEntries[$0] }].compactMap { $0 }
        return rows.filter { $0.status == .current || $0.status == .repeating }.map(\.progress).max() ?? 0
    }

    func nextEpisode(_ anime: Anime) -> Int? {
        let rows = [aniEntries[anime.id], anime.idMal.flatMap { malEntries[$0] }].compactMap { $0 }
        let active = rows.filter { $0.status == .current || $0.status == .repeating }
        let limit = anime.episodeCount ?? anime.episodes
        guard let progress = active.map(\.progress).max(), progress >= 0, progress < 100_000,
              limit.map({ progress < $0 }) ?? true,
              anime.isEpisodeAired(progress + 1) else { return nil }
        return progress + 1
    }

    func connect(_ provider: Provider) {
        guard !busy, let window = NSApp.keyWindow else { return }
        busy = true
        message = "Waiting for \(provider.rawValue)…"
        Task {
            defer { busy = false }
            do {
                let token = try await Authorization(window: window).signIn(provider)
                try token.store(provider)
                signedIn.insert(provider)
                await reload()
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                message = "Sign-in cancelled."
            } catch {
                message = "Sign-in couldn’t finish. Check your account and try again."
            }
        }
    }

    func disconnect(_ provider: Provider) {
        tokenStore.delete(provider)
        signedIn.remove(provider)
        loadedProviders.remove(provider)
        if provider == .aniList {
            aniEntries = [:]
            entryIDs = [:]
            aniWatching = []
            aniAllMedia = []
        } else {
            malEntries = [:]
            malWatching = []
            malAllMedia = []
        }
        for i in pending.indices { pending[i].providers.remove(provider) }
        persist()
        message = ""
        onLoaded?()
    }

    func refresh() {
        guard connected, !busy else { return }
        busy = true
        Task {
            await reload()
            busy = false
        }
    }

    private func reload(notify: Bool = true) async {
        let providers = Provider.allCases.filter(signedIn.contains)
        let failures = await withTaskGroup(of: (Provider, Error)?.self) { group in
            for provider in providers {
                group.addTask { @MainActor in
                    do {
                        if provider == .aniList { try await self.loadAniList() }
                        else { try await self.loadMAL() }
                        try await self.flush(provider)
                        return nil
                    } catch { return (provider, error) }
                }
            }
            return await group.reduce(into: [(Provider, Error)]()) { if let failure = $1 { $0.append(failure) } }
        }
        let failedProviders = Set(failures.map(\.0))
        for provider in providers where !failedProviders.contains(provider) {
            loadedProviders.insert(provider)
        }
        let ended = failures.filter { ($0.1 as? URLError)?.code == .userAuthenticationRequired }.map(\.0)
        // Asks for a new sign-in. Episodes waiting to be sent stay queued for it.
        signedIn.subtract(ended)
        loadedProviders.subtract(ended)
        message = Self.summary(ended: ended, failed: failures.map(\.0).filter { !ended.contains($0) })
        if notify { onLoaded?() }
    }

    static func summary(ended: [Provider], failed: [Provider]) -> String {
        func names(_ list: [Provider]) -> String { list.map(\.rawValue).sorted().joined(separator: " and ") }
        var parts: [String] = []
        if !ended.isEmpty { parts.append("Sign in to \(names(ended)) again to keep syncing.") }
        if !failed.isEmpty { parts.append("Couldn’t reach \(names(failed)). Check your connection and try again.") }
        return parts.isEmpty ? "Lists updated." : parts.joined(separator: " ")
    }

    private func token(_ provider: Provider) async throws -> String {
        guard let stored = tokenStore.read(provider) else { throw URLError(.userAuthenticationRequired) }
        if let expiry = stored.expiresAt, expiry < Date().addingTimeInterval(60) {
            guard provider == .mal, let refresh = stored.refresh_token else { throw URLError(.userAuthenticationRequired) }
            let renewed = try await Authorization.malToken(["grant_type": "refresh_token", "refresh_token": refresh])
            try renewed.store(provider)
            return renewed.access_token
        }
        return stored.access_token
    }

    private func request(_ provider: Provider, path: String = "", method: String = "POST", body: Data? = nil) async throws -> Data {
        let base = provider == .aniList ? "https://graphql.anilist.co" : "https://api.myanimelist.net/v2"
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = method
        request.setValue("Bearer " + (try await token(provider)), forHTTPHeaderField: "Authorization")
        request.setValue(provider == .aniList ? "application/json" : "application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode
        // AniList answers 400 for a token it no longer accepts.
        if code == 401 || (provider == .aniList && code == 400 && String(decoding: data, as: UTF8.self).contains("Invalid token")) {
            throw URLError(.userAuthenticationRequired)
        }
        guard let status = code,
              (200..<300).contains(status) || (method == "DELETE" && status == 404) else { throw URLError(.badServerResponse) }
        return data
    }

    private func graph(_ query: String, variables: [String: Any] = [:]) async throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let data = try await request(.aniList, body: body)
        guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              result["errors"] == nil, let payload = result["data"] else { throw URLError(.badServerResponse) }
        return try JSONSerialization.data(withJSONObject: payload)
    }

    private func loadAniList() async throws {
        let viewer = try JSONDecoder().decode(AniList.self, from: await graph("{Viewer{id}}"))
        guard let id = viewer.Viewer?.id else { throw URLError(.userAuthenticationRequired) }
        let query = """
        query($id:Int) {
          MediaListCollection(userId:$id,type:ANIME) {
            lists { entries { id status progress score(format:POINT_10) repeat media { \(Catalog.fields) isAdult } } }
          }
        }
        """
        let result = try JSONDecoder().decode(AniList.self, from: await graph(query, variables: ["id": id]))
        guard let lists = result.MediaListCollection?.lists else { throw URLError(.badServerResponse) }
        aniEntries = [:]
        entryIDs = [:]
        aniWatching = []
        aniAllMedia = []
        for row in lists.flatMap(\.entries) where !row.media.isRestricted {
            guard aniEntries[row.media.id] == nil else { continue }
            entryIDs[row.media.id] = row.id
            aniEntries[row.media.id] = ListEntry(status: row.status, progress: row.progress, score: Int(row.score.rounded()), rewatches: row.repeat)
            aniAllMedia.append(row.media)
            if row.status == .current || row.status == .repeating { aniWatching.append(row.media) }
        }
    }

    private func loadMAL() async throws {
        var rows: [MAL.Row] = []
        var offset = 0
        while true {
            let path = "/users/@me/animelist?fields=list_status,num_episodes,nsfw,main_picture,status&sort=list_updated_at&limit=500&offset=\(offset)"
            let result = try JSONDecoder().decode(MAL.self, from: await request(.mal, path: path, method: "GET"))
            rows += result.data
            guard result.paging.next != nil, !result.data.isEmpty else { break }
            offset += result.data.count
        }
        applyMAL(rows)
        let ids = malWatching.compactMap(\.idMal)
        if let matches = try? await Catalog.matchingMAL(ids) {
            malWatching = malWatching.map { title in matches.first { $0.matches(title) } ?? title }
        }
    }

    func applyMAL(_ rows: [MAL.Row]) {
        var entries: [Int: ListEntry] = [:]
        var titles: [Anime] = []
        var all: [Anime] = []
        for row in rows where entries[row.node.id] == nil {
            let status = row.list_status
            let state = status.is_rewatching == true ? ListStatus.repeating : ListStatus.allCases.first { $0.mal == status.status } ?? .planning
            entries[row.node.id] = ListEntry(status: state, progress: status.num_episodes_watched,
                                             score: status.score ?? 0, rewatches: status.num_times_rewatched ?? 0)
            if let anime = row.node.anime {
                all.append(anime)
                if state == .current || state == .repeating { titles.append(anime) }
            }
        }
        malEntries = entries
        malWatching = titles
        malAllMedia = all
    }

    func watched(_ anime: Anime, episode: Int) {
        guard connected, !anime.isRestricted else { return }
        let providers = signedIn.filter { $0 == .aniList ? anime.id > 0 : anime.idMal != nil }
        guard !providers.isEmpty else { return }
        pending.removeAll { $0.anime.id == anime.id && $0.episode <= episode }
        pending.append(Pending(anime: anime, episode: episode, providers: providers))
        persist()
        refresh()
    }

    private func persist() {
        pending.removeAll { $0.providers.isEmpty }
        defaults?.set(try? JSONEncoder().encode(pending), forKey: "pendingTrackerUpdates")
    }

    private func flush(_ provider: Provider) async throws {
        for change in pending where change.providers.contains(provider) {
            let existing = provider == .aniList ? aniEntries[change.anime.id] : change.anime.idMal.flatMap { malEntries[$0] }
            if (existing?.progress ?? 0) < change.episode && existing?.status != .dropped && existing?.status != .completed {
                let status: ListStatus = change.episode == change.anime.episodes ? .completed : .current
                let updated = ListEntry(status: status, progress: change.episode, score: existing?.score ?? 0, rewatches: existing?.rewatches ?? 0)
                try await write(provider, anime: change.anime, entry: updated, automatic: true)
                if provider == .aniList { aniEntries[change.anime.id] = updated }
                else if let id = change.anime.idMal { malEntries[id] = updated }
            }
            if let index = pending.firstIndex(where: { $0.anime.id == change.anime.id && $0.episode == change.episode }) {
                pending[index].providers.remove(provider)
            }
            persist()
        }
    }

    /// Merges a local edit with a remote change made on AniList/MAL since the list was last loaded.
    /// Keeps each side's changed fields; when both changed progress/rewatches, keeps the higher value
    /// unless the user explicitly lowered progress while remote stayed unchanged.
    static func resolveConflict(base: ListEntry?, local: ListEntry, remote: ListEntry?) -> (merged: ListEntry, conflict: Bool) {
        guard let remote, remote != base, remote != local else {
            return (local, false)
        }
        guard let base else {
            // Entry was created on the website since last load; merge non-zero fields and keep higher progress.
            let merged = ListEntry(
                status: local.status,
                progress: max(local.progress, remote.progress),
                score: local.score != 0 ? local.score : remote.score,
                rewatches: max(local.rewatches, remote.rewatches)
            )
            return (merged, true)
        }
        let status = local.status != base.status ? local.status : remote.status
        let progress: Int
        if local.progress != base.progress && remote.progress != base.progress {
            progress = max(local.progress, remote.progress)
        } else if local.progress != base.progress {
            progress = local.progress
        } else {
            progress = remote.progress
        }
        let score = local.score != base.score ? local.score : remote.score
        let rewatches: Int
        if local.rewatches != base.rewatches && remote.rewatches != base.rewatches {
            rewatches = max(local.rewatches, remote.rewatches)
        } else if local.rewatches != base.rewatches {
            rewatches = local.rewatches
        } else {
            rewatches = remote.rewatches
        }
        let merged = ListEntry(status: status, progress: progress, score: score, rewatches: rewatches)
        return (merged, merged != local)
    }

    func edit(_ anime: Anime, entry: ListEntry?) async -> Bool {
        guard canEdit(anime), !busy else { return false }
        busy = true
        defer { busy = false }
        let baseByProvider: [Provider: ListEntry?] = [
            .aniList: aniEntries[anime.id],
            .mal: anime.idMal.flatMap { malEntries[$0] }
        ]
        pending.removeAll { $0.anime.id == anime.id }
        persist()
        if entry != nil {
            // Pull latest remote state first so concurrent website edits aren't silently clobbered.
            await reload(notify: false)
        }
        var errors: [String] = []
        var hadConflict = false
        for provider in signedIn {
            if provider == .aniList && anime.id <= 0 || provider == .mal && anime.idMal == nil { continue }
            var toWrite = entry
            if let local = entry {
                let remote = provider == .aniList ? aniEntries[anime.id] : anime.idMal.flatMap { malEntries[$0] }
                let resolved = Self.resolveConflict(base: baseByProvider[provider] ?? nil, local: local, remote: remote)
                toWrite = resolved.merged
                if resolved.conflict { hadConflict = true }
            }
            do {
                try await write(provider, anime: anime, entry: toWrite, automatic: false)
            } catch { errors.append(provider.rawValue) }
        }
        if !errors.isEmpty {
            message = "Couldn’t update \(errors.joined(separator: " and "))."
            return false
        }
        await reload()
        if hadConflict {
            message = "Saved your changes and kept newer updates made on the website."
        }
        return true
    }

    private func write(_ provider: Provider, anime: Anime, entry: ListEntry?, automatic: Bool) async throws {
        if provider == .mal {
            guard let id = anime.idMal else { throw URLError(.badURL) }
            let path = "/anime/\(id)/my_list_status"
            guard let entry else { _ = try await request(.mal, path: path, method: "DELETE"); return }
            var fields = ["status": entry.status.mal, "num_watched_episodes": String(entry.progress)]
            if !automatic {
                fields["score"] = String(entry.score)
                fields["num_times_rewatched"] = String(entry.rewatches)
                fields["is_rewatching"] = String(entry.status == .repeating)
            }
            _ = try await request(.mal, path: path, method: "PATCH", body: form(fields))
            return
        }
        guard let entry else {
            if let id = entryIDs[anime.id] {
                _ = try await graph("mutation($id:Int){DeleteMediaListEntry(id:$id){deleted}}", variables: ["id": id])
            }
            return
        }
        var params = ["mediaId": anime.id, "status": entry.status.rawValue, "progress": entry.progress] as [String: Any]
        if !automatic {
            params["scoreRaw"] = entry.score * 10
            params["repeat"] = entry.rewatches
        }
        let query = """
        mutation($mediaId:Int,$status:MediaListStatus,$progress:Int,$scoreRaw:Int,$repeat:Int) {
          SaveMediaListEntry(mediaId:$mediaId,status:$status,progress:$progress,scoreRaw:$scoreRaw,repeat:$repeat){id}
        }
        """
        _ = try await graph(query, variables: params)
    }
}
