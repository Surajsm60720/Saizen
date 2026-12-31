import SwiftUI

enum Section: String, CaseIterable {
    case home = "Home"
    case search = "Search"
    case schedule = "Schedule"
    case modules = "Modules"
    case adult = "Adult"
    case adultModules = "Adult modules"
    case downloads = "Downloads"
    case settings = "Settings"

    var icon: String {
        switch self {
        case .home: "house.fill"
        case .search: "magnifyingglass"
        case .schedule: "calendar"
        case .modules: "puzzlepiece.extension.fill"
        case .adult: "shield.fill"
        case .adultModules: "puzzlepiece.extension.fill"
        case .downloads: "arrow.down.circle.fill"
        case .settings: "gearshape"
        }
    }
}

struct HomeCache: Codable, Equatable {
    var trending: [Anime] = []
    var popular: [Anime] = []
    var topRated: [Anime] = []
    var topGenres: [String] = []
    var genrePicks: [Anime] = []
    var prequelsSequels: [Anime] = []
    var savedAt: Date = Date()

    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Saizen", isDirectory: true).appendingPathComponent("home-cache.json")
    }

    static func load(from url: URL = defaultURL) -> HomeCache? {
        guard let data = try? Data(contentsOf: url), data.count <= 4_000_000,
              var decoded = try? JSONDecoder().decode(HomeCache.self, from: data) else { return nil }
        decoded.trending = decoded.trending.filter { !$0.isRestricted }
        decoded.popular = decoded.popular.filter { !$0.isRestricted }
        decoded.topRated = decoded.topRated.filter { !$0.isRestricted }
        decoded.genrePicks = decoded.genrePicks.filter { !$0.isRestricted }
        decoded.prequelsSequels = decoded.prequelsSequels.filter { !$0.isRestricted }
        return decoded.trending.isEmpty ? nil : decoded
    }

    func save(to url: URL = defaultURL) {
        let clean = HomeCache(
            trending: trending.filter { !$0.isRestricted },
            popular: popular.filter { !$0.isRestricted },
            topRated: topRated.filter { !$0.isRestricted },
            topGenres: topGenres,
            genrePicks: genrePicks.filter { !$0.isRestricted },
            prequelsSequels: prequelsSequels.filter { !$0.isRestricted },
            savedAt: Date()
        )
        guard !clean.trending.isEmpty else { return }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(clean), data.count <= 4_000_000 {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func clearPersonalization(at url: URL = defaultURL) {
        guard let existing = load(from: url) else { return }
        HomeCache(
            trending: existing.trending,
            popular: existing.popular,
            topRated: existing.topRated,
            topGenres: [],
            genrePicks: [],
            prequelsSequels: []
        ).save(to: url)
    }
}

@MainActor
@Observable
final class Library {
    private(set) var section: Section = .home
    var detail: Anime?
    var detailStack: [Anime] = []
    /// The open tab for each title, so Back returns to the same place.
    var detailTabs: [Int: Detail.Tab] = [:]
    var person: Person?
    private var personStack: [Person] = []
    var player: Playback?
    var query = "" {
        didSet {
            if !incognito { defaults?.set(query, forKey: "searchQuery") }
        }
    }
    var filters = SearchFilters() {
        didSet {
            if !incognito { defaults?.set(try? JSONEncoder().encode(filters), forKey: "searchFilters") }
        }
    }
    var page = 1
    var hasMore = false
    var topRated: [Anime] = []
    var collections = Collections()
    var downloads = Downloads()
    var trackers: Trackers
    var appearance = Appearance()
    var trending: [Anime] = []
    var popular: [Anime] = []
    var topGenres: [String] = []
    var genrePicks: [Anime] = []
    var prequelsSequels: [Anime] = []
    var homeCached = false
    var results: [Anime] = []
    var homeError = false
    var fallback = false
    var searchFallback = false
    var searchError = false
    var searching = false
    var homeReload = 0
    var searchReload = 0
    var searchFocus = 0
    let history = History()
    var incognito: Bool {
        didSet {
            guard incognito != oldValue else { return }
            if incognito { history.pauseSync() }
            stop()
            defaults?.set(incognito, forKey: "incognito")
            if !incognito { privateHistory.clear() }
            resetSearch()
        }
    }
    private let privateHistory = History(defaults: nil)
    var activeHistory: History { incognito ? privateHistory : history }
    var continueWatching: [Checkpoint] {
        let local = activeHistory.entries.filter { !$0.anime.isRestricted }
        guard !incognito else { return local }
        var items = local
        for anime in trackers.watching {
            guard let number = trackers.nextEpisode(anime), !history.isHidden(anime) else { continue }
            let remote = Checkpoint(anime: anime, episode: number, position: 0, duration: 0)
            if let index = items.firstIndex(where: { $0.anime.matches(anime) }) {
                if items[index].episode < number { items[index] = remote }
            } else {
                items.append(remote)
            }
        }
        return Array(items.prefix(24))
    }

    enum WatchState: Equatable {
        case play(episode: Int, label: String)
        case caughtUp(label: String)
        case unreleased(label: String)

        var playableEpisode: Int? {
            if case .play(let ep, _) = self { return ep }
            return nil
        }

        var label: String {
            switch self {
            case .play(_, let label), .caughtUp(let label), .unreleased(let label): return label
            }
        }

        var symbol: String {
            switch self {
            case .play: return "play.fill"
            case .caughtUp, .unreleased: return "clock"
            }
        }
    }

    var playbackNotice: String?
    var fetchTitleByID: (Int) async throws -> Anime = { try await Catalog.byID($0) }

    func resumeEpisode(_ anime: Anime, fallbackCount: Int? = nil) -> Int? {
        let local = activeHistory.checkpoint(for: anime)?.episode
        let candidate: Int?
        if !incognito, let remote = trackers.nextEpisode(anime) {
            candidate = max(local ?? 0, remote)
        } else {
            candidate = local
        }
        guard let candidate, anime.isEpisodeAired(candidate, fallbackCount: fallbackCount) else { return nil }
        return candidate
    }

    private func hasUpcomingEpisodes(_ anime: Anime, airedCount: Int) -> Bool {
        if let next = anime.nextAiringEpisode, next.episode > airedCount { return true }
        if anime.status == "RELEASING" {
            if let total = anime.episodes { return airedCount < total }
            return true
        }
        if let total = anime.episodes, airedCount < total { return true }
        return false
    }

    private func isCaughtUp(_ anime: Anime, airedCount: Int) -> Bool {
        guard airedCount > 0, hasUpcomingEpisodes(anime, airedCount: airedCount) else { return false }
        let localWatchedMax = activeHistory.watched[anime.id]?.max() ?? 0
        let remoteProgress = incognito ? 0 : trackers.activeProgress(anime)
        return max(localWatchedMax, remoteProgress) >= airedCount
    }

    func watchState(for anime: Anime, fallbackCount: Int? = nil) -> WatchState {
        let airedCount = anime.airedCount(fallbackCount: fallbackCount)
        if airedCount == 0 {
            let label = anime.nextAiringEpisode?.episode == 1 ? anime.airDateLabel(for: 1) : "Not aired yet"
            return .unreleased(label: label)
        }
        if let resume = resumeEpisode(anime, fallbackCount: fallbackCount) {
            return .play(episode: resume, label: "Continue EP \(resume)")
        }
        if let airedCount, isCaughtUp(anime, airedCount: airedCount) {
            let nextEp = airedCount + 1
            let label: String
            if let next = anime.nextAiringEpisode, next.episode == nextEp {
                label = anime.airDateLabel(for: nextEp)
            } else {
                label = "Caught up"
            }
            return .caughtUp(label: label)
        }
        return .play(episode: 1, label: "Watch")
    }

    func updateCachedTitle(_ fresh: Anime) {
        if detail?.id == fresh.id { detail = fresh }
        activeHistory.refreshAnime(fresh)
        if !incognito && !fresh.isRestricted {
            OfflineDownloadMeta.saveTitle(fresh)
        }
    }
    let modules = Modules()
    let adultModules = Modules(adult: true)
    var adultMode: Bool {
        didSet {
            defaults?.set(adultMode, forKey: "adultMode")
            if adultMode {
                history.pauseSync()
                if !(defaults?.bool(forKey: "adultPrimed") ?? false) {
                    incognito = true
                    defaults?.set(true, forKey: "adultPrimed")
                }
            } else {
                if section == .adult || section == .adultModules { navigate(.home) }
                privateHistory.clear()
                incognito = false
            }
        }
    }

    private var previousSection: Section?
    private var previousDetail: Anime?
    var canGoBack: Bool { player != nil || person != nil || detail != nil || section != .home }

    func openPerson(_ next: Person) {
        if let person { personStack.append(person) }
        person = next
    }

    func open(_ anime: Anime) {
        guard !anime.isRestricted else { return }
        if let detail { detailStack.append(detail) }
        personStack.removeAll()
        person = nil
        detail = anime
    }

    private let homeCacheURL: URL
    private let defaults: UserDefaults?
    private var personalizationGeneration = 0

    init(homeCacheURL: URL = HomeCache.defaultURL, trackers: Trackers? = nil, defaults: UserDefaults? = .standard) {
        self.homeCacheURL = homeCacheURL
        self.defaults = defaults
        self.trackers = trackers ?? Trackers()
        self.incognito = defaults?.bool(forKey: "incognito") ?? false
        self.adultMode = defaults?.bool(forKey: "adultMode") ?? false
        resetSearch()
        if let cached = HomeCache.load(from: homeCacheURL) {
            trending = cached.trending
            popular = cached.popular
            topRated = cached.topRated
            topGenres = cached.topGenres
            genrePicks = cached.genrePicks
            prequelsSequels = cached.prequelsSequels
            homeCached = true
        }
        history.onCompletion = { [weak self] anime, episode in
            self?.trackers.watched(anime, episode: episode)
        }
        self.trackers.onLoaded = { [weak self] in
            Task { @MainActor in await self?.loadPersonalization() }
        }
    }

    private func resetSearch() {
        let saved = defaults?.data(forKey: "searchFilters")
        query = incognito ? "" : defaults?.string(forKey: "searchQuery") ?? ""
        filters = incognito ? SearchFilters() : saved.flatMap { try? JSONDecoder().decode(SearchFilters.self, from: $0) } ?? SearchFilters()
        results = []
        page = 1
        hasMore = false
        searchReload += 1
    }

    var preferencesPane: Preferences.Pane = .playback

    func navigate(_ destination: Section) {
        guard adultMode || (destination != .adult && destination != .adultModules) else { return }
        stop()
        previousSection = nil
        previousDetail = nil
        detailStack = []
        personStack.removeAll()
        person = nil
        detail = nil
        section = destination
        if destination == .search { searchFocus += 1 }
    }

    func openModulesForPlayback() {
        previousSection = section
        previousDetail = detail
        detail = nil
        section = .modules
    }

    func back() {
        if player != nil {
            stop()
        } else if let previousSection {
            section = previousSection
            detail = previousDetail
            self.previousSection = nil
            previousDetail = nil
        } else if person != nil {
            person = personStack.popLast()
        } else if detail != nil {
            detail = detailStack.popLast()
        } else {
            navigate(.home)
        }
    }

    func stop() {
        guard let player else { return }
        player.stop()
        self.player = nil
        if !incognito && !adultMode { history.sync() }
    }

    func watch(_ anime: Anime, episode: Int? = nil, source: StreamCandidate? = nil) {
        guard !anime.isSourceMaterial && !anime.isRestricted else { return }
        let number: Int
        if let episode {
            number = episode
        } else {
            switch watchState(for: anime) {
            case .play(let ep, _):
                number = ep
            case .caughtUp(let label), .unreleased(let label):
                playbackNotice = label
                return
            }
        }
        if !anime.isEpisodeAired(number) {
            guard anime.id > 0 else {
                playbackNotice = "Episode \(number): \(anime.airDateLabel(for: number))"
                return
            }
            Task { @MainActor in
                await refreshAndWatch(anime, episode: number, source: source)
            }
            return
        }
        startPlayback(anime, episode: number, source: source)
    }

    func refreshAndWatch(_ anime: Anime, episode number: Int, source: StreamCandidate? = nil) async {
        if let fresh = try? await fetchTitleByID(anime.id) {
            updateCachedTitle(fresh)
            if fresh.isEpisodeAired(number) {
                startPlayback(fresh, episode: number, source: source)
                return
            }
            playbackNotice = "Episode \(number): \(fresh.airDateLabel(for: number))"
            return
        }
        playbackNotice = "Episode \(number): \(anime.airDateLabel(for: number))"
    }

    private func startPlayback(_ anime: Anime, episode number: Int, source: StreamCandidate?) {
        detail = anime
        if source == nil, let job = downloads.saved(anime.id, number, incognito: incognito) {
            playSaved(job, anime: anime)
            return
        }
        guard modules.hasEnabled else {
            modules.needsSource = true
            return
        }
        stop()
        let session = Playback(anime: anime, episode: number, history: activeHistory)
        player = session
        if let source { session.play(source) } else { session.start() }
        downloads.saveNext(anime, after: number, incognito: incognito)
    }

    func playPrivate(_ anime: Anime, episode: Int, sources: [StreamCandidate], selected: StreamCandidate) {
        guard adultMode else { return }
        stop()
        let session = Playback(anime: anime, episode: episode, history: privateHistory)
        player = session
        session.play(selected, alternatives: sources)
    }

    func playSaved(_ job: SaizenDownloadRecord, anime: Anime? = nil) {
        guard job.isAdult != true || adultMode else { return }
        stop()
        do {
            try DownloadCoordinator.shared.playLibraryItem(id: job.id) { [self] url, _, job in
                let media = anime ?? OfflineDownloadMeta.loadTitle(id: job.mediaId) ?? Anime.saved(job)
                let savedTracks = OfflineDownloadMeta.loadSubtitles(jobId: job.id)
                let session = Playback(anime: media, episode: job.episode, history: job.isAdult == true ? privateHistory : activeHistory)
                player = session
                session.play(StreamCandidate(
                    url: url,
                    moduleId: "Saved",
                    kind: job.kind == "hls" ? .hls : .mp4,
                    subtitle: savedTracks.first?.url,
                    subtitleTracks: savedTracks
                ))
            }
        } catch {
            downloads.error = "This download is missing. Check the download folder."
        }
    }

    func loadHome() async {
        homeError = false
        let hadCache = !trending.isEmpty && homeCached
        async let first = try? Catalog.fetch(.trending)
        async let second = try? Catalog.fetch(.seasonal)
        async let top = try? Catalog.fetch(.top)
        let (a, b) = await (first, second)
        let c = await top
        guard !Task.isCancelled else { return }
        let fetchedTrending = a ?? b ?? []
        if !fetchedTrending.isEmpty {
            trending = fetchedTrending
            popular = a == nil ? [] : b ?? []
            if let c, !c.isEmpty { topRated = c }
            fallback = false
            homeCached = false
            homeError = false
            saveHomeCache()
        } else {
            var filters = SearchFilters()
            filters.sort = "POPULARITY_DESC"
            let alternate = try? await Fallback.search("", filters: filters, page: 1)
            guard !Task.isCancelled else { return }
            if let items = alternate?.items, !items.isEmpty {
                trending = items
                fallback = true
                homeCached = false
                homeError = false
            } else if hadCache || !trending.isEmpty {
                homeCached = true
                homeError = false
            } else {
                homeError = true
            }
        }
        await loadPersonalization()
    }

    func loadPersonalization() async {
        personalizationGeneration += 1
        let generation = personalizationGeneration
        guard !incognito, trackers.connected else {
            if !trackers.connected {
                topGenres = []
                genrePicks = []
                prequelsSequels = []
                HomeCache.clearPersonalization(at: homeCacheURL)
            }
            return
        }
        let kept = trackers.keptMedia
        guard !kept.isEmpty else {
            // Only clear saved suggestions when every signed-in provider actually loaded empty.
            // On app launch, offline, or after a failed tracker reload, keep the cached rails intact.
            if trackers.hasLoadedAllSignedIn {
                topGenres = []
                genrePicks = []
                prequelsSequels = []
                HomeCache.clearPersonalization(at: homeCacheURL)
            }
            return
        }
        let genres = Trackers.deriveTopGenres(from: kept, limit: 3)
        let onList = trackers.allAniListIDs
        let onMal = trackers.allMalIDs
        let orderedSeedIDs = Self.prioritizedSuggestionSeedIDs(from: kept, trackers: trackers)
        async let picks = genres.isEmpty ? nil : (try? Catalog.genrePopular(genres: genres, excluding: onList, excludingMal: onMal))
        async let related = orderedSeedIDs.isEmpty ? nil : (try? Catalog.prequelsSequels(for: orderedSeedIDs, excluding: onList, excludingMal: onMal))
        let (loadedPicks, loadedRelated) = await (picks, related)
        guard !Task.isCancelled, generation == personalizationGeneration, !incognito, trackers.connected else { return }
        if !genres.isEmpty {
            if let loadedPicks {
                topGenres = genres
                genrePicks = loadedPicks
            }
        } else if trackers.hasLoadedAllSignedIn {
            topGenres = []
            genrePicks = []
        }
        if !orderedSeedIDs.isEmpty {
            if let loadedRelated { prequelsSequels = loadedRelated }
        } else if trackers.hasLoadedAllSignedIn {
            prequelsSequels = []
        }
        saveHomeCache()
    }

    /// Stable, sensible seed order for Prequels & Sequels: watching/repeating first, then highest scored, then ID.
    static func prioritizedSuggestionSeedIDs(from media: [Anime], trackers: Trackers) -> [Int] {
        func priority(_ anime: Anime) -> (Int, Int, Int) {
            let entry = trackers.entry(anime)
            let bucket: Int
            switch entry?.status {
            case .current, .repeating: bucket = 0
            case .completed: bucket = 1
            case .paused: bucket = 2
            case .planning: bucket = 3
            default: bucket = 4
            }
            let score = entry?.score ?? 0
            return (bucket, -score, anime.id)
        }
        let sorted = media.filter { $0.id > 0 }.sorted { priority($0) < priority($1) }
        return Catalog.orderedUniqueIDs(sorted.map(\.id), limit: 40)
    }

    private func saveHomeCache() {
        guard !trending.isEmpty else { return }
        let existing = HomeCache.load(from: homeCacheURL)
        HomeCache(
            trending: trending,
            popular: popular,
            topRated: topRated,
            topGenres: incognito ? (existing?.topGenres ?? []) : topGenres,
            genrePicks: incognito ? (existing?.genrePicks ?? []) : genrePicks,
            prequelsSequels: incognito ? (existing?.prequelsSequels ?? []) : prequelsSequels
        ).save(to: homeCacheURL)
    }

    func browse(_ filters: SearchFilters) {
        query = ""
        self.filters = filters
        navigate(.search)
    }

    static func collectFilteredPages(
        startPage: Int,
        existingIDs: Set<Int>,
        minCount: Int = 12,
        maxPages: Int = 5,
        include: (Anime) -> Bool,
        fetchPage: (Int) async throws -> (items: [Anime], more: Bool)
    ) async throws -> (items: [Anime], lastPage: Int, more: Bool) {
        var collected: [Anime] = []
        var known = existingIDs
        var current = startPage
        var lastFetched = startPage
        var hasNext = true
        var fetched = 0

        while fetched < maxPages && hasNext {
            try Task.checkCancellation()
            let response = try await fetchPage(current)
            lastFetched = current
            hasNext = response.more
            fetched += 1
            for item in response.items where include(item) {
                if known.insert(item.id).inserted {
                    collected.append(item)
                }
            }
            if collected.count >= minCount { break }
            current += 1
        }
        return (collected, lastFetched, hasNext)
    }

    func search(more: Bool = false) async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchError = false
        if !more {
            searchFallback = false
            results = []
            page = 1
            hasMore = false
        }
        searching = !term.isEmpty || filters.active
        guard searching else { return }
        let target = more ? page + 1 : 1
        let requestedFilters = filters
        let filterMembership = !incognito && requestedFilters.membership != "Any"
        let wantInList = requestedFilters.membership == "In my list"
        do {
            if !more { try await Task.sleep(for: .milliseconds(320)) }
            var usedFallback = searchFallback
            let batch = try await Self.collectFilteredPages(
                startPage: target,
                existingIDs: Set(results.map(\.id)),
                minCount: filterMembership ? 12 : 1,
                maxPages: filterMembership ? 5 : 1,
                include: { [trackers] anime in
                    guard filterMembership else { return true }
                    return trackers.contains(anime) == wantInList
                },
                fetchPage: { pageNum in
                    do {
                        let pageResult = try await Catalog.searchPage(term: term, filters: requestedFilters, page: pageNum)
                        usedFallback = false
                        return pageResult
                    } catch {
                        try Task.checkCancellation()
                        let fallbackResult = try await Fallback.search(term, filters: requestedFilters, page: pageNum)
                        usedFallback = true
                        return fallbackResult
                    }
                }
            )
            try Task.checkCancellation()
            guard term == query.trimmingCharacters(in: .whitespacesAndNewlines), filters == requestedFilters else { return }
            searchFallback = usedFallback
            results += batch.items
            hasMore = batch.more
            page = batch.lastPage
        } catch {
            if Task.isCancelled { return }
            searchError = true
        }
        searching = false
    }
}

@MainActor
@Observable
final class Modules {
    let adult: Bool
    private(set) var installed: [InstalledModule] = []
    private(set) var extra = ModuleLibraryClient.extraCatalogURLs()
    private(set) var testing: Set<String> = []
    private(set) var results: [String: (ok: Bool, message: String)] = [:]
    /// When the source list last loaded in full.
    private(set) var checkedAt: Date?
    @ObservationIgnored private var testRun: Task<Void, Never>?

    init(adult: Bool = false, installed: [InstalledModule]? = nil) {
        self.adult = adult
        if let installed {
            self.installed = installed
        } else {
            refresh()
        }
    }
    private(set) var catalog: [ModuleCatalogEntry] = []
    var needsSource = false
    var loading = false
    var unavailableCatalogs: [URL] = []
    var installing: String?
    var error: String?
    var hasEnabled: Bool { installed.contains(where: \.enabled) }

    @ObservationIgnored private var reloadAfter = false

    func load() async {
        // A catalog added or removed during a load has to show up too.
        guard !loading else { reloadAfter = true; return }
        loading = true
        defer { loading = false; reloadAfter = false }
        repeat {
            reloadAfter = false
            let result = await ModuleLibraryClient.loadCatalogs()
            guard !Task.isCancelled else { return }
            unavailableCatalogs = result.unavailable
            catalog = eligible(result.entries)
            if !catalog.isEmpty { checkedAt = .now }
        } while reloadAfter
    }

    func eligible(_ entries: [ModuleCatalogEntry]) -> [ModuleCatalogEntry] {
        let otherIDs = Set(ModuleStore.shared.list().filter { $0.nsfw != adult }.map(\.id))
        return entries.filter {
            $0.isNsfw == adult && $0.type?.lowercased() == "anime" &&
            $0.streamType?.lowercased().contains("torrent") != true &&
            $0.status?.lowercased() == "active" && !otherIDs.contains($0.id) &&
            URL(string: $0.scriptUrl)?.scheme?.lowercased() == "https" && URL(string: $0.scriptUrl)?.host != nil
        }
    }

    func install(_ entries: [ModuleCatalogEntry]) async {
        guard installing == nil else { return }
        let targets = eligible(entries)
        guard !targets.isEmpty else { error = "No eligible sources in this catalog."; return }
        var failures: [String] = []
        defer { installing = nil }
        for entry in targets {
            installing = entry.id
            do { try await ModuleStore.shared.install(from: entry) }
            catch { failures.append(entry.sourceName) }
        }
        refresh()
        if !failures.isEmpty {
            error = "Couldn’t install " + failures.joined(separator: ", ") + ". Check your connection and try again."
        }
    }

    func installCustom(url: URL, name: String) async {
        guard installing == nil else { return }
        installing = url.absoluteString
        defer { installing = nil }
        do {
            try await ModuleStore.shared.install(customScriptURL: url, name: name, nsfw: adult)
            refresh()
        } catch {
            self.error = "Couldn’t install this script. Check the HTTPS address and try again."
        }
    }

    func move(_ module: InstalledModule, by offset: Int) {
        guard let index = installed.firstIndex(where: { $0.id == module.id }),
              installed.indices.contains(index + offset) else { return }
        var ids = installed.map(\.id)
        ids.swapAt(index, index + offset)
        do { try ModuleStore.shared.reorder(ids: ids); refresh() }
        catch { self.error = "Couldn’t reorder modules." }
    }

    /// Tests four sources at a time and shows each result as it arrives.
    func test(_ modules: [InstalledModule], query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard testing.isEmpty, !modules.isEmpty, !query.isEmpty else { return }
        testing = Set(modules.map(\.id))
        for module in modules { results[module.id] = nil }
        testRun = Task {
            // Sources list a title under different names, so a test needs all of them.
            // The exact name, or else the best-known match: text rank alone can pick a spin-off.
            let matches = adult ? [] : (try? await Catalog.fetch(.popular, search: query)) ?? []
            func plain(_ name: String) -> String { name.lowercased().filter { $0.isLetter || $0.isNumber } }
            let anime = matches.first { [$0.title.romaji, $0.title.english, $0.title.native].contains { plain($0 ?? "") == plain(query) } }
                ?? matches.first
            let lookup = ShowLookup(query, query: nil, aliases: anime?.aliases ?? [], expected: nil,
                                    format: anime?.format, id: anime?.id ?? 0)
            await withTaskGroup(of: (String, (ok: Bool, message: String)).self) { group in
                var waiting = modules[...]
                func start() {
                    guard !Task.isCancelled, let module = waiting.popFirst() else { return }
                    group.addTask { [adult] in
                        (module.id, adult ? await Self.search(module, query) : await StreamResolver.check(module, lookup: lookup))
                    }
                }
                for _ in 0..<4 { start() }
                while let (id, result) = await group.next() {
                    guard !Task.isCancelled else { continue }
                    testing.remove(id)
                    results[id] = result
                    start()
                }
            }
            if !Task.isCancelled { testing = [] }
        }
    }

    func stopTesting() {
        testRun?.cancel()
        testing = []
    }

    /// Adult sources are only searched. Nothing about them is recorded.
    private nonisolated static func search(_ module: InstalledModule, _ query: String) async -> (ok: Bool, message: String) {
        guard !AdultBrowser.blocks(query) else { return (false, "Not tested. Try another title.") }
        do {
            let code = try await ModuleStore.shared.loadScriptSource(for: module.id)
            let session = try ModuleResolveSession(moduleId: module.id, scriptSource: code,
                                                   baseURL: module.baseUrl.flatMap(URL.init(string:)))
            defer { session.teardown() }
            let count = try await session.searchResults(query).count
            if count == 0 { return (false, "Doesn’t have “\(query)”. Try another title.") }
            return (true, count == 1 ? "Works. Found 1 title." : "Works. Found \(count) titles.")
        } catch {
            return (false, "The source didn’t respond. Try again, or update it.")
        }
    }

    /// The sources the catalog brought, or nil when it couldn't be read.
    func addCatalog(_ url: URL) async -> [ModuleCatalogEntry]? {
        do {
            let result = try await ModuleLibraryClient.importCatalog(from: url)
            extra = result.urls
            await load()
            return eligible(result.entries)
        } catch {
            self.error = "Couldn’t load this catalog. Check the HTTPS address."
            return nil
        }
    }

    func removeCatalog(_ url: URL) async {
        extra = ModuleLibraryClient.removeExtraCatalogURL(url)
        await load()
    }

    func change(_ module: InstalledModule, remove: Bool = false) {
        do {
            if remove {
                try ModuleStore.shared.remove(id: module.id)
                results[module.id] = nil
            } else {
                try ModuleStore.shared.setEnabled(id: module.id, enabled: !module.enabled)
            }
            refresh()
        } catch {
            self.error = "Couldn’t save changes to \(module.name)."
        }
    }

    private func refresh() {
        installed = ModuleStore.shared.list().filter { $0.nsfw == adult }
    }
}
