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
            if !incognito { UserDefaults.standard.set(query, forKey: "searchQuery") }
        }
    }
    var filters = SearchFilters() {
        didSet {
            if !incognito { UserDefaults.standard.set(try? JSONEncoder().encode(filters), forKey: "searchFilters") }
        }
    }
    var page = 1
    var hasMore = false
    var topRated: [Anime] = []
    var collections = Collections()
    var downloads = Downloads()
    var trackers = Trackers()
    var appearance = Appearance()
    var trending: [Anime] = []
    var popular: [Anime] = []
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
    var incognito = UserDefaults.standard.bool(forKey: "incognito") {
        didSet {
            guard incognito != oldValue else { return }
            if incognito { history.pauseSync() }
            stop()
            UserDefaults.standard.set(incognito, forKey: "incognito")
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

    func resumeEpisode(_ anime: Anime) -> Int? {
        let local = activeHistory.checkpoint(for: anime)?.episode
        guard !incognito, let remote = trackers.nextEpisode(anime) else { return local }
        return max(local ?? 0, remote)
    }
    let modules = Modules()
    let adultModules = Modules(adult: true)
    var adultMode = UserDefaults.standard.bool(forKey: "adultMode") {
        didSet {
            UserDefaults.standard.set(adultMode, forKey: "adultMode")
            if adultMode {
                history.pauseSync()
                if !UserDefaults.standard.bool(forKey: "adultPrimed") {
                    incognito = true
                    UserDefaults.standard.set(true, forKey: "adultPrimed")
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

    init() {
        resetSearch()
        history.onCompletion = { [weak self] anime, episode in
            self?.trackers.watched(anime, episode: episode)
        }
    }

    private func resetSearch() {
        let saved = UserDefaults.standard.data(forKey: "searchFilters")
        query = incognito ? "" : UserDefaults.standard.string(forKey: "searchQuery") ?? ""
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
        detail = anime
        let number = episode ?? resumeEpisode(anime) ?? 1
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
                let media = anime ?? Anime.saved(job)
                let session = Playback(anime: media, episode: job.episode, history: job.isAdult == true ? privateHistory : activeHistory)
                player = session
                session.play(StreamCandidate(url: url, moduleId: "Saved", kind: job.kind == "hls" ? .hls : .mp4))
            }
        } catch {
            downloads.error = "This download is missing. Check the download folder."
        }
    }

    func loadHome() async {
        homeError = false
        async let first = try? Catalog.fetch(.trending)
        async let second = try? Catalog.fetch(.seasonal)
        async let top = try? Catalog.fetch(.top)
        let (a, b) = await (first, second)
        guard !Task.isCancelled else { return }
        trending = a ?? b ?? []
        popular = a == nil ? [] : b ?? []
        homeError = trending.isEmpty
        topRated = await top ?? []
        if homeError {
            var filters = SearchFilters()
            filters.sort = "POPULARITY_DESC"
            let alternate = try? await Fallback.search("", filters: filters, page: 1)
            guard !Task.isCancelled else { return }
            trending = alternate?.items ?? []
            fallback = !trending.isEmpty
            homeError = trending.isEmpty
        } else {
            fallback = false
        }
    }

    func browse(_ filters: SearchFilters) {
        query = ""
        self.filters = filters
        navigate(.search)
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
        do {
            if !more { try await Task.sleep(for: .milliseconds(320)) }
            let response: (items: [Anime], more: Bool)
            do {
                response = try await Catalog.searchPage(term: term, filters: requestedFilters, page: target)
                searchFallback = false
            } catch {
                try Task.checkCancellation()
                response = try await Fallback.search(term, filters: requestedFilters, page: target)
                searchFallback = true
            }
            try Task.checkCancellation()
            guard term == query.trimmingCharacters(in: .whitespacesAndNewlines), filters == requestedFilters else { return }
            let known = Set(results.map(\.id))
            results += response.items.filter { !known.contains($0.id) }
            hasMore = response.more
            page = target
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
    var testResult: String?
    var testing: String?

    init(adult: Bool = false) {
        self.adult = adult
        refresh()
    }
    private(set) var catalog: [ModuleCatalogEntry] = []
    var needsSource = false
    var loading = false
    var unavailableCatalogs: [URL] = []
    var installing: String?
    var error: String?
    var hasEnabled: Bool { installed.contains(where: \.enabled) }

    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let urls = [ModuleLibraryClient.catalogURL] + extra
        var results = Array<[ModuleCatalogEntry]?>(repeating: nil, count: urls.count)
        await withTaskGroup(of: (Int, [ModuleCatalogEntry]?).self) { group in
            for (index, url) in urls.enumerated() {
                group.addTask { (index, try? await ModuleLibraryClient.fetchCatalog(from: url)) }
            }
            for await (index, entries) in group { results[index] = entries }
        }
        guard !Task.isCancelled else { return }
        unavailableCatalogs = urls.indices.filter { results[$0] == nil }.map { urls[$0] }
        catalog = eligible(ModuleLibraryClient.merge(results.compactMap { $0 }))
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

    func test(_ module: InstalledModule, query: String) async {
        guard testing == nil else { return }
        testing = module.id
        defer { testing = nil }
        let lookup = ShowLookup(query, query: nil, aliases: [], expected: nil, format: nil, id: 0)
        let found = await StreamResolver.resolveOnModule(module, lookup: lookup, episodes: [1])
        let height = found[1]?.map { StreamResolver.parseQuality($0.quality) }.max() ?? 0
        testResult = height > 0 ? "Episode 1 opened at \(height)p." : "No verified source for episode 1."
    }

    func addCatalog(_ url: URL) async {
        do {
            let result = try await ModuleLibraryClient.importCatalog(from: url)
            extra = result.urls
            await load()
            if adult { await install(result.entries) }
        } catch { self.error = "Couldn’t load this catalog. Check the HTTPS address." }
    }

    func removeCatalog(_ url: URL) async {
        extra = ModuleLibraryClient.removeExtraCatalogURL(url)
        await load()
    }

    func change(_ module: InstalledModule, remove: Bool = false) {
        do {
            if remove {
                try ModuleStore.shared.remove(id: module.id)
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
