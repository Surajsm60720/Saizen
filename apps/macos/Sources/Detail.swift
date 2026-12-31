import SwiftUI

struct Detail: View {
    enum Tab: String, CaseIterable { case episodes = "Episodes", about = "About", relations = "Relations" }

    let library: Library
    let anime: Anime
    @Environment(Appearance.self) private var appearance
    @State private var episode = 1
    @State private var editing = false
    @State private var batch = false
    @State private var sourceEpisode: Int?
    @State private var info: TitleInfo?
    @State private var liveAnime: Anime?
    @State private var episodeInfo: EpisodeInfo?
    @State private var franchise: [Anime] = []
    @State private var franchiseSavedAt: Date?
    @State private var themes: ThemeNames.Themes?
    @State private var showAll = false
    @State private var copied = ""
    @State private var page = 0
    @State private var detailsFailed = false
    @State private var retry = 0

    private var currentAnime: Anime {
        var resolved = liveAnime ?? anime
        if resolved.status == nil, let status = info?.status {
            resolved.status = status
        }
        return resolved
    }

    private var availableCount: Int? {
        currentAnime.airedCount(fallbackCount: episodeInfo?.episodeCount)
    }

    private var count: Int? {
        let total = currentAnime.episodes ?? episodeInfo?.episodeCount
        if let total, let avail = availableCount { return max(total, avail) }
        return total ?? availableCount
    }

    private var tab: Binding<Tab> {
        Binding(get: { library.detailTabs[anime.id] ?? .episodes }, set: { library.detailTabs[anime.id] = $0 })
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    hero(width: proxy.size.width)
                    Picker("Section", selection: tab) {
                        ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.large)
                    .frame(maxWidth: 420)
                    .padding(.top, 22)
                    .accessibilityLabel("Title section")
                    VStack(alignment: .leading, spacing: 0) {
                        switch tab.wrappedValue {
                        case .episodes: episodes
                        case .about: about
                        case .relations: relations
                        }
                    }
                    .frame(maxWidth: Metrics.readable, alignment: .leading)
                    .padding(.horizontal, Metrics.margin)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 40)
                }
            }
        }
        .background(Color.cinema)
        .task(id: retry) {
            guard anime.id > 0 else { return }
            detailsFailed = false
            if info == nil, let cached = TitleDetailCache.load(id: anime.id) {
                info = cached.info
                if episodeInfo == nil { episodeInfo = cached.episodeInfo }
                if franchise.isEmpty {
                    franchise = cached.franchise
                    franchiseSavedAt = cached.franchiseSavedAt
                }
                if themes == nil { themes = cached.themes }
            }
            if !library.incognito && !anime.isRestricted {
                OfflineDownloadMeta.saveTitle(currentAnime)
            }
            if anime.status == nil || anime.nextAiringEpisode != nil || anime.status == "RELEASING" || anime.status == "NOT_YET_RELEASED" {
                if let fresh = try? await library.fetchTitleByID(anime.id), !Task.isCancelled {
                    liveAnime = fresh
                    library.updateCachedTitle(fresh)
                }
            }
            do {
                let loaded = try await TitleInfo.load(anime.id)
                info = loaded
                if franchise.isEmpty { franchise = loaded.watchOrder(currentAnime) }
                let result = await TitleInfo.loadFranchiseWithStatus(
                    root: currentAnime,
                    seedEdges: loaded.relations.edges,
                    useCache: !library.incognito && !anime.isRestricted
                )
                if !Task.isCancelled {
                    let merged = TitleInfo.mergeFranchise(
                        existing: franchise,
                        existingSavedAt: franchiseSavedAt,
                        result: result
                    )
                    franchise = merged.items
                    franchiseSavedAt = merged.savedAt
                    if !library.incognito && !anime.isRestricted {
                        TitleDetailCache(info: loaded, episodeInfo: episodeInfo, franchise: merged.items,
                                         themes: themes, franchiseSavedAt: merged.savedAt).save(id: anime.id)
                    }
                }
            } catch {
                if !Task.isCancelled && info == nil { detailsFailed = true }
            }
        }
        .task {
            guard anime.id > 0 else { return }
            if let loaded = await EpisodeInfo.load(anime.id) {
                episodeInfo = loaded
                if !library.incognito && !anime.isRestricted {
                    TitleDetailCache(info: info, episodeInfo: loaded, franchise: franchise,
                                     themes: themes, franchiseSavedAt: franchiseSavedAt).save(id: anime.id)
                }
            }
        }
        .onChange(of: count) { page = 0 }
        .task {
            if let loaded = await ThemeNames.load(anilistId: anime.id > 0 ? anime.id : nil, malId: anime.idMal) {
                themes = loaded
                if !library.incognito && !anime.isRestricted {
                    TitleDetailCache(info: info, episodeInfo: episodeInfo, franchise: franchise,
                                     themes: loaded, franchiseSavedAt: franchiseSavedAt).save(id: anime.id)
                }
            }
        }
        // Not in Incognito or low data mode, because nobody has asked for a video yet.
        .task {
            guard anime.id > 0, !library.incognito, !anime.isRestricted, !UserDefaults.standard.bool(forKey: "lowData"),
                  (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            await withTaskCancellationHandler {
                await StreamResolver.shared.prepare(
                    title: anime.name, anilistId: anime.id, query: anime.title.romaji,
                    aliases: anime.aliases, expectedEpisodes: anime.episodes, format: anime.format)
            } onCancel: { StreamResolver.shared.stopPreparing() }
        }
        .sheet(isPresented: $editing) {
            ListEntrySheet(library: library, anime: anime, entry: library.trackers.entry(anime) ?? ListEntry())
        }
        .sheet(isPresented: $batch) { BatchSave(library: library, anime: currentAnime, count: availableCount ?? 0) }
        .sheet(isPresented: Binding(get: { sourceEpisode != nil }, set: { if !$0 { sourceEpisode = nil } })) {
            if let sourceEpisode { SourcePicker(library: library, anime: currentAnime, episode: sourceEpisode) }
        }
    }

    // MARK: Hero

    private func hero(width: CGFloat) -> some View {
        let height: CGFloat = width >= 980 ? 480 : 400
        return ZStack(alignment: .bottom) {
            Artwork(url: anime.bannerImage ?? anime.coverImage.extraLarge ?? anime.coverImage.large)
                .frame(height: height)
                .overlay {
                    LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0),
                                           .init(color: .clear, location: 0.3),
                                           .init(color: Color.cinema.opacity(0.75), location: 0.68),
                                           .init(color: .cinema, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            VStack(spacing: 10) {
                Text(anime.name)
                    .font(.heading(width >= 980 ? 44 : 34))
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.6), radius: 12)
                    .textSelection(.enabled)
                    .help(anime.aliases.first { $0 != anime.name } ?? anime.name)
                Text(metadata).font(.ui(14)).foregroundStyle(Color.text2)
                actions.padding(.top, 8)
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, Metrics.margin)
            .padding(.bottom, 4)
        }
        .frame(height: height)
        .clipped()
    }

    private var metadata: String {
        let count = anime.episodes.map { $0 == 1 ? "1 episode" : "\($0) episodes" }
        return [anime.format.map(Anime.formatLabel), anime.seasonYear.map(String.init), count,
                anime.averageScore.map { "\($0)%" }].compactMap { $0 }.joined(separator: " · ")
    }

    private var actions: some View {
        let watchState = library.watchState(for: currentAnime, fallbackCount: episodeInfo?.episodeCount)
        return HStack(spacing: 10) {
            WatchButton(library: library, anime: currentAnime, fallbackCount: episodeInfo?.episodeCount, fill: true)
                .keyboardShortcut(.return, modifiers: .command)
                .help("Watch (⌘↩)")
                .frame(minWidth: 200, maxWidth: 340)
            Button {
                if let ep = watchState.playableEpisode {
                    sourceEpisode = ep
                }
            } label: {
                Image(systemName: "list.bullet")
            }
            .buttonStyle(RoundIconButtonStyle())
            .disabled(watchState.playableEpisode == nil)
            .help("Choose source")
            .accessibilityLabel("Choose source")
            if let availableCount, availableCount > 0 {
                Button { batch = true } label: { Image(systemName: "arrow.down.circle") }
                    .buttonStyle(RoundIconButtonStyle())
                    .disabled(library.downloads.resolving)
                    .help("Save episodes")
                    .accessibilityLabel("Save")
            }
            if !library.incognito {
                CollectionMenu(collections: library.collections, anime: anime)
                let canEdit = library.trackers.canEdit(anime)
                Button {
                    if canEdit { editing = true } else {
                        library.preferencesPane = .accounts
                        library.navigate(.settings)
                    }
                } label: { Image(systemName: canEdit ? "square.and.pencil" : "person.crop.circle.badge.plus") }
                    .buttonStyle(RoundIconButtonStyle())
                    .help(canEdit ? "Edit list" : "Connect accounts")
                    .accessibilityLabel(canEdit ? "Edit list" : "Connect accounts")
            }
        }
    }

    // MARK: Episodes

    @ViewBuilder private var episodes: some View {
        if !library.incognito {
            GroupedSection {
                ToggleRow(title: "Save next episode", detail: "Downloads the next episode while you watch.", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: "autoSave.\(anime.id)") },
                    set: { UserDefaults.standard.set($0, forKey: "autoSave.\(anime.id)") }
                ))
            }
            .padding(.top, 24)
        }
        if library.downloads.resolving {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(library.downloads.status).font(.ui(13)).foregroundStyle(Color.text2)
            }
            .padding(.top, 14)
        }
        if count == 0 {
            EmptyState(symbol: "clock", title: "No episodes yet", message: "Check back when this title airs.")
        } else if let count {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: "Episodes", accessory: count > 50 ? nil : String(count))
                if count > 50 {
                    Picker("Episodes", selection: $page) {
                        ForEach(0...((count - 1) / 50), id: \.self) { page in
                            Text("\(page * 50 + 1)–\(min(count, page * 50 + 50))").tag(page)
                        }
                    }
                    .labelsHidden().fixedSize()
                    .accessibilityLabel("Episode range")
                }
            }
            .padding(.top, 28).padding(.bottom, 6)
            LazyVStack(spacing: 0) {
                ForEach(Array(1...count).dropFirst(page * 50).prefix(50), id: \.self) { number in
                    row(number)
                }
            }
            .id(page)
        } else {
            SectionHeader(title: "Episodes").padding(.top, 28).padding(.bottom, 10)
            HStack(spacing: 14) {
                Stepper("Episode \(episode)", value: $episode, in: 1...9999).font(.ui(14))
                Spacer()
            }
            row(episode)
        }
    }

    private func row(_ number: Int) -> some View {
        let meta = episodeInfo?.episodes[String(number)]
        let progress = library.activeHistory.checkpoint(for: anime)
        let job = library.downloads.visible(incognito: library.incognito).first { $0.mediaId == anime.id && $0.episode == number }
        let watched = library.activeHistory.watched[anime.id]?.contains(number) == true ||
            (!library.incognito && (library.trackers.entry(anime)?.progress ?? 0) >= number)
        let unreleased = !currentAnime.isEpisodeAired(number, fallbackCount: episodeInfo?.episodeCount)
        var status: String?
        var tint: Color?
        if unreleased {
            status = currentAnime.airDateLabel(for: number)
        } else if let job {
            status = job.status == "completed" ? "Saved" : "In queue"
        } else if progress?.episode == number, let progress {
            status = progress.position > 0 && progress.duration > progress.position
                ? "\(Int(ceil((progress.duration - progress.position) / 60))) min left" : "Continue"
            tint = appearance.accent
        } else if watched {
            status = "Watched"
        } else {
            status = "Available"
        }
        let subtitle = ["Episode \(number)", meta?.runtime.map { "\($0) min" }, status].compactMap { $0 }.joined(separator: " · ")
        let title = meta?.name ?? "Episode \(number)"
        return HStack(spacing: 4) {
            ListRow(title: title, subtitle: subtitle, subtitleTint: tint, showsSeparator: false) {
                guard !unreleased else { return }
                library.watch(currentAnime, episode: number)
            } leading: {
                Artwork(url: meta?.image ?? anime.bannerImage ?? anime.coverImage.large)
                    .frame(width: 128, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(alignment: .bottom) {
                        if !unreleased, progress?.episode == number, let progress, progress.duration > 0 {
                            ProgressView(value: min(1, progress.position / progress.duration))
                                .progressViewStyle(.linear).tint(appearance.accent).padding(.horizontal, 6).padding(.bottom, 4)
                        }
                    }
                    .opacity((watched && status == "Watched") || unreleased ? 0.6 : 1)
            } trailing: {
                Image(systemName: unreleased ? "clock" : "play.fill").font(.ui(12)).foregroundStyle(Color.text3)
            }
            .disabled(unreleased)
            .accessibilityLabel(unreleased ? "Episode \(number), \(title)" : "Play episode \(number), \(title)")
            .accessibilityValue([meta?.runtime.map { "\($0) min" }, status].compactMap { $0 }.joined(separator: ", "))
            .help(meta?.overview ?? title)
            if !unreleased {
                Menu {
                    episodeMenu(number, job: job, watched: watched)
                } label: {
                    Image(systemName: "ellipsis").frame(width: 30, height: 34)
                }
                .menuStyle(.button).buttonStyle(PressFeedback())
                .menuIndicator(.hidden).fixedSize()
                .foregroundStyle(Color.text2)
                .accessibilityLabel("Episode \(number) options")
            }
        }
        .contextMenu {
            if !unreleased {
                episodeMenu(number, job: job, watched: watched)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.hairline).frame(height: 0.5).padding(.leading, 150)
        }
    }

    @ViewBuilder private func episodeMenu(_ number: Int, job: SaizenDownloadRecord?, watched: Bool) -> some View {
        Button("Play") { library.watch(currentAnime, episode: number) }
        Button("Choose source") { sourceEpisode = number }
        Button("Save episode") { library.downloads.save(currentAnime, episodes: [number], incognito: library.incognito) }
            .disabled(job != nil || library.downloads.resolving)
        Button("Mark watched") { library.activeHistory.markWatched(currentAnime, episode: number) }.disabled(watched)
    }

    // MARK: About

    @ViewBuilder private var about: some View {
        if !anime.synopsis.isEmpty {
            SectionHeader(title: "Story").padding(.top, 28).padding(.bottom, 10)
            Text(anime.synopsis.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.ui(15)).lineSpacing(4).lineLimit(showAll ? nil : 6)
                .foregroundStyle(.white.opacity(0.9))
                .frame(maxWidth: 720, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if anime.synopsis.count > 360 {
                Button(showAll ? "Show less" : "Read more") { showAll.toggle() }
                    .buttonStyle(PressFeedback()).font(.ui(14, .medium)).foregroundStyle(appearance.accent)
                    .padding(.top, 8)
            }
        }
        let facts = information
        if !facts.isEmpty {
            SectionHeader(title: "Information").padding(.top, 28).padding(.bottom, 10)
            GroupedSection {
                ForEach(facts, id: \.0) { FactRow(label: $0.0, value: $0.1) }
            }
            .frame(maxWidth: 560)
        }
        if let themes, !themes.openings.isEmpty || !themes.endings.isEmpty {
            SectionHeader(title: "Opening & Ending").padding(.top, 28).padding(.bottom, 6)
            VStack(spacing: 0) {
                songs(themes.openings, kind: "Opening")
                songs(themes.endings, kind: "Ending")
            }
        }
        if let info {
            ForEach(["Characters", "Voice actors", "Staff"], id: \.self) { group in
                people(group, items: info.people(group))
            }
        } else if detailsFailed {
            EmptyState(symbol: "wifi.exclamationmark", title: "Couldn’t load cast and staff",
                       message: "Check your connection and try again.") {
                Button("Retry") { retry += 1 }.buttonStyle(.bordered)
            }
        } else if anime.id > 0 {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.top, 32)
                .accessibilityLabel("Loading cast and staff")
        }
    }

    private var information: [(String, String)] {
        func clean(_ raw: String?) -> String? {
            raw.map { $0.replacingOccurrences(of: "_", with: " ").capitalized }
        }
        var rows: [(String, String)] = []
        if let value = clean(info?.status) { rows.append(("Status", value)) }
        if let format = anime.format { rows.append(("Format", Anime.formatLabel(format))) }
        if let studio = info?.studios.edges.first?.node.name { rows.append(("Studio", studio)) }
        if let value = clean(info?.source) { rows.append(("Source", value)) }
        if !anime.genres.isEmpty { rows.append(("Genres", anime.genres.joined(separator: ", "))) }
        if let native = anime.title.native, native != anime.name { rows.append(("Native title", native)) }
        return rows
    }

    private func songs(_ titles: [String], kind: String) -> some View {
        ForEach(titles, id: \.self) { title in
            ListRow(title: title, subtitle: kind) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(title, forType: .string)
                copied = title
            } leading: {
                Image(systemName: "music.note").frame(width: 36, height: 36)
                    .background(Color.cell, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .foregroundStyle(Color.text2)
            } trailing: {
                Image(systemName: copied == title ? "checkmark" : "doc.on.doc").font(.ui(13))
                    .foregroundStyle(copied == title ? appearance.accent : Color.text3)
            }
            .help("Copy song name")
            .accessibilityLabel("\(kind), \(title). Copy song name")
        }
    }

    @ViewBuilder private func people(_ title: String, items: [Person]) -> some View {
        if !items.isEmpty {
            SectionHeader(title: title, accessory: String(items.count)).padding(.top, 28).padding(.bottom, 12)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(items) { person in
                        PersonCard(person: person) { library.openPerson(person) }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: Relations

    @ViewBuilder private var relations: some View {
        if let info {
            let types = Dictionary(info.relations.edges.compactMap { edge in edge.node.map { ($0.id, edge.relationType) } },
                                   uniquingKeysWith: { first, _ in first })
            let order = franchise.count > 1 ? franchise : info.watchOrder(anime)
            if order.count > 1 {
                SectionHeader(title: "Watch order").padding(.top, 28).padding(.bottom, 6)
                relationList(order, types: types)
            }
            if !info.sourceMaterial.isEmpty {
                SectionHeader(title: "Source material").padding(.top, 28).padding(.bottom, 6)
                relationList(info.sourceMaterial, types: types)
            }
            let similar = info.recommendations.nodes.compactMap(\.mediaRecommendation).filter { !$0.isRestricted }
            if !similar.isEmpty {
                SectionHeader(title: "More like this").padding(.top, 28).padding(.bottom, 12)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(similar) { item in
                            Poster(anime: item) { library.open(item) }.frame(width: 132)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if order.count <= 1 && info.sourceMaterial.isEmpty && similar.isEmpty {
                EmptyState(symbol: "rectangle.stack", title: "No related titles")
            }
        } else if detailsFailed {
            EmptyState(symbol: "wifi.exclamationmark", title: "Couldn’t load related titles",
                       message: "Check your connection and try again.") {
                Button("Retry") { retry += 1 }.buttonStyle(.bordered)
            }
        } else if anime.id <= 0 {
            EmptyState(symbol: "rectangle.stack", title: "No related titles")
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.top, 32)
                .accessibilityLabel("Loading related titles")
        }
    }

    private func relationList(_ items: [Anime], types: [Int: String]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let current = item.id == anime.id
                let relation = types[item.id].map { $0.replacingOccurrences(of: "_", with: " ").capitalized }
                let subtitle = current ? "This title"
                    : [relation, item.format.map(Anime.formatLabel), item.seasonYear.map(String.init)].compactMap { $0 }.joined(separator: " · ")
                ListRow(title: item.name, subtitle: subtitle, subtitleTint: current ? appearance.accent : nil,
                        separatorInset: 62, showsSeparator: index < items.count - 1) {
                    if !current { library.open(item) }
                } leading: {
                    Artwork(url: item.coverImage.large).frame(width: 48, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } trailing: {
                    if !current { Chevron() }
                }
                .disabled(current)
            }
        }
    }
}
