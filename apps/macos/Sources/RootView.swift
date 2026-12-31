import SwiftUI

struct RootView: View {
    @Bindable var library: Library
    @Environment(\.scenePhase) private var scenePhase
    @Environment(Appearance.self) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    var body: some View {
        ZStack {
            if library.section == .home {
                Home(library: library)
                    .accessibilityHidden(library.detail != nil)
                    .allowsHitTesting(library.detail == nil)
            }
            if library.section == .search {
                Search(library: library)
                    .accessibilityHidden(library.detail != nil)
                    .allowsHitTesting(library.detail == nil)
            } else if library.section == .schedule {
                Schedule(library: library)
                    .accessibilityHidden(library.detail != nil)
                    .allowsHitTesting(library.detail == nil)
            } else if library.section == .modules {
                ModuleBrowser(modules: library.modules)
            }
            if library.section == .adult && library.adultMode {
                AdultBrowser(library: library)
            } else if library.section == .adultModules && library.adultMode {
                ModuleBrowser(modules: library.adultModules)
            }
            if library.section == .settings {
                Preferences(library: library)
            } else if library.section == .downloads {
                DownloadBrowser(library: library)
            }
            if let anime = library.detail {
                Group {
                    if anime.isSourceMaterial { SourceMaterial(library: library, anime: anime) }
                    else { Detail(library: library, anime: anime) }
                }
                    .id(anime.id)
                    .accessibilityHidden(library.person != nil)
                    .allowsHitTesting(library.person == nil)
                    // Keeps ⌘↩ from starting the title behind a profile.
                    .disabled(library.person != nil)
            }
            if let person = library.person {
                PersonProfile(library: library, person: person).id(PersonProfile.Key(person))
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: library.person?.id)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: library.detail?.id)
        .background(Color.cinema)
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .top) { navigation }
        .disabled(library.player != nil)
        .allowsHitTesting(library.player == nil)
        .accessibilityHidden(library.player != nil)
        .overlay {
            if let session = library.player {
                PlayerScreen(library: library, session: session).id(ObjectIdentifier(session))
            }
        }
        .overlay(alignment: .bottom) {
            if let notice = library.downloads.notice {
                Label(notice, systemImage: "arrow.down.circle.fill")
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .modifier(GlassChrome())
                    .padding(.bottom, 32)
                    .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(3))
                        if !Task.isCancelled { library.downloads.notice = nil }
                    }
            } else if let notice = library.playbackNotice {
                Label(notice, systemImage: "clock")
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .modifier(GlassChrome())
                    .padding(.bottom, 32)
                    .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(3))
                        if !Task.isCancelled { library.playbackNotice = nil }
                    }
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: library.downloads.notice)
        .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: library.playbackNotice)
        .font(.ui(14))
        .foregroundStyle(.white)
        .alert("Choose a module to watch", isPresented: Binding(
            get: { library.modules.needsSource }, set: { library.modules.needsSource = $0 }
        )) {
            Button("Modules") { library.openModulesForPlayback() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Install or enable a streaming module first.")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            library.stop()
        }
        .onDisappear { library.stop() }
        .onChange(of: library.incognito) {
            if !library.incognito && !library.adultMode {
                library.history.sync()
                library.trackers.refresh()
            }
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active && !library.incognito && !library.adultMode {
                if library.player == nil { library.history.sync() }
                library.trackers.refresh()
            }
        }
        .alert("Downloads", isPresented: Binding(
            get: { library.downloads.error != nil }, set: { if !$0 { library.downloads.error = nil } }
        )) { Button("OK") {} } message: { Text(library.downloads.error ?? "") }
        .task(id: library.homeReload) {
            if library.trending.isEmpty || library.fallback || library.homeCached { await library.loadHome() }
        }
    }

    private var navigation: some View {
        HStack {
            if library.canGoBack {
                Button { library.back() } label: {
                    Image(systemName: "chevron.left").frame(width: 36, height: 36)
                }
                .modifier(GlassChrome())
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityLabel("Back")
            } else {
                Text("Saizen").font(.heading(library.adultMode ? 19 : 22)).shadow(color: .black.opacity(0.5), radius: 6)
            }
            Spacer()
            Button {
                library.incognito.toggle()
            } label: {
                Image(systemName: "eye.slash.fill")
                    .foregroundStyle(library.incognito ? appearance.accent : .white)
                    .frame(width: 36, height: 36)
            }
            .modifier(GlassChrome())
            .accessibilityLabel(library.incognito ? "Turn off Incognito" : "Turn on Incognito")
            .help(library.incognito ? "Leave Incognito" : "Incognito")
            Button { library.navigate(.settings) } label: {
                Image(systemName: "gearshape").frame(width: 36, height: 36)
            }
            .modifier(GlassChrome())
            .accessibilityLabel("Settings")
            .help("Settings (⌘,)")
        }
        .overlay {
            HStack(spacing: 2) {
                ForEach([Section.home, .search, .schedule, .modules] + (library.adultMode ? [.adult] : []), id: \.self) { item in
                    Button { library.navigate(item) } label: {
                        Label(item.rawValue, systemImage: item.icon)
                            .font(.ui(13, .semibold))
                            .padding(.horizontal, library.adultMode ? 6 : 12)
                            .frame(height: 36)
                            .foregroundStyle(library.section == item ? appearance.accent : .white)
                            .background {
                                if library.section == item {
                                    Capsule().fill(.white.opacity(0.16))
                                        .matchedGeometryEffect(id: "selection", in: selection)
                                }
                            }
                    }
                }
            }
            .padding(4)
            .modifier(GlassChrome())
            .animation(reduceMotion ? nil : .smooth(duration: 0.27), value: library.section)
        }
        .buttonStyle(PressFeedback())
        .padding(.horizontal, library.adultMode ? 18 : 32)
        .padding(.top, 18)
    }
}

struct Home: View {
    let library: Library
    @Environment(Appearance.self) private var appearance
    @State private var slide = 0
    @State private var paused = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("continueWatching") private var showHistory = true

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !library.trending.isEmpty {
                        hero(width: proxy.size.width)
                    } else if library.homeError {
                        EmptyState(symbol: "wifi.exclamationmark", title: "Couldn’t load Home",
                                   message: "Check your connection and try again.") {
                            Button("Retry") { library.homeReload += 1 }.buttonStyle(.bordered)
                        }
                        .frame(height: 420)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).frame(height: 420)
                            .accessibilityLabel("Loading Home")
                    }
                    if library.fallback {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle").foregroundStyle(Color.text2)
                            Text("Showing MyAnimeList while AniList is unavailable.").foregroundStyle(Color.text2)
                            Button("Retry AniList") { library.homeReload += 1 }.buttonStyle(.bordered).controlSize(.small)
                        }
                        .font(.ui(13))
                        .padding(.horizontal, Metrics.margin).padding(.top, 12)
                    } else if library.homeCached && !Connectivity.shared.online {
                        HStack(spacing: 10) {
                            Image(systemName: "wifi.slash").foregroundStyle(Color.text2)
                            Text("Showing your last saved Home while offline.").foregroundStyle(Color.text2)
                        }
                        .font(.ui(13))
                        .padding(.horizontal, Metrics.margin).padding(.top, 12)
                    }
                    let resume = library.continueWatching
                    if showHistory && !resume.isEmpty {
                        SectionHeader(title: library.incognito ? "This session" : "Continue Watching")
                            .padding(.horizontal, Metrics.margin).padding(.top, 28).padding(.bottom, 12)
                        ScrollView(.horizontal) {
                            LazyHStack(alignment: .top, spacing: 14) {
                                ForEach(resume) { entry in
                                    WideCard(entry: entry) { library.watch(entry.anime, episode: entry.episode) }
                                        .contextMenu {
                                            Button("Details") { library.detail = entry.anime }
                                            Button("Remove from Continue Watching") { library.activeHistory.remove(entry) }
                                        }
                                }
                            }
                            .padding(.horizontal, Metrics.margin)
                        }
                        .scrollIndicators(.hidden)
                    }
                    if !library.incognito {
                        ForEach(library.collections.lists) { list in
                            rail(list.name, items: list.items)
                        }
                        if !showHistory { rail("Watching", items: library.trackers.watching) }
                        rail("Prequels & sequels", items: library.prequelsSequels)
                        if !library.topGenres.isEmpty && !library.genrePicks.isEmpty {
                            let picked = Array(library.topGenres.prefix(2))
                            rail("Because you watch \(picked.joined(separator: " & "))",
                                 items: library.genrePicks,
                                 sort: "POPULARITY_DESC",
                                 genres: Set(picked))
                        }
                    }
                    rail("Trending now", items: library.trending, sort: "TRENDING_DESC")
                    rail("Popular this season", items: library.popular, sort: "POPULARITY_DESC")
                    rail("Top rated", items: library.topRated, sort: "SCORE_DESC")
                }
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
        }
        .buttonStyle(PressFeedback())
    }

    private func hero(width: CGFloat) -> some View {
        let slides = Array(library.trending.filter { $0.bannerImage != nil }.prefix(8))
        let pool = slides.isEmpty ? Array(library.trending.prefix(8)) : slides
        // Favour shorter titles so the name never covers most of the artwork.
        let short = pool.filter { $0.name.count <= 36 }
        let items = short.count >= 3 ? short : pool
        let featured = items[slide % items.count]
        let running = !paused && !reduceMotion && scenePhase == .active && library.detail == nil
        let height: CGFloat = width >= 980 ? 520 : 440
        return ZStack(alignment: .bottom) {
            Backdrop(anime: featured).id(featured.id).transition(.opacity)
                .frame(height: height).clipped()
            VStack(spacing: 10) {
                Text(featured.name).font(.heading(width >= 980 ? 46 : 36))
                    .multilineTextAlignment(.center)
                    .shadow(color: .black.opacity(0.6), radius: 12).lineLimit(2).minimumScaleFactor(0.6)
                    .help(featured.name)
                Text(featured.shortMetadata).font(.ui(14)).foregroundStyle(Color.text2)
                HStack(spacing: 10) {
                    WatchButton(library: library, anime: featured)
                    Button("Details") { library.detail = featured }
                        .buttonStyle(SecondaryButtonStyle())
                }
                .padding(.top, 6)
                HStack(spacing: 2) {
                    ForEach(items.indices, id: \.self) { index in
                        Button {
                            slide = index
                            paused = true
                        } label: {
                            Capsule().fill(index == slide % items.count ? Color.white : .white.opacity(0.35))
                                .frame(width: index == slide % items.count ? 18 : 6, height: 6)
                                .frame(width: 24, height: 24).contentShape(Rectangle())
                        }
                        .accessibilityLabel(items[index].name)
                        .accessibilityAddTraits(index == slide % items.count ? .isSelected : [])
                    }
                    if !reduceMotion {
                        Button { paused.toggle() } label: {
                            Image(systemName: paused ? "play.fill" : "pause.fill").font(.ui(10))
                                .foregroundStyle(Color.text2).frame(width: 24, height: 24)
                        }
                        .accessibilityLabel(paused ? "Play slideshow" : "Pause slideshow")
                        .help(paused ? "Play slideshow" : "Pause slideshow")
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, Metrics.margin)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .task(id: running) {
            guard running else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(6.5)) } catch { return }
                slide = (slide + 1) % items.count
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: featured.id)
    }

    @ViewBuilder private func rail(_ title: String, items: [Anime], sort: String? = nil, genres: Set<String> = []) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: title, accessory: sort == nil ? nil : "View more", action: sort.map { sort in {
                    var filters = SearchFilters()
                    filters.sort = sort
                    filters.genres = genres
                    if title == "Popular this season" { filters.useCurrentSeason() }
                    library.browse(filters)
                } })
                .padding(.horizontal, Metrics.margin)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(items) { anime in
                            Poster(anime: anime) { library.detail = anime }
                                .frame(width: 142, alignment: .top)
                        }
                    }
                    .padding(.horizontal, Metrics.margin)
                }
                .scrollIndicators(.hidden)
            }
            .padding(.top, 28)
        }
    }
}

/// A wide artwork card with progress, for Continue Watching.
struct WideCard: View {
    let entry: Checkpoint
    let action: () -> Void
    @Environment(Appearance.self) private var appearance
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Artwork(url: entry.anime.bannerImage ?? entry.anime.coverImage.large)
                    .frame(width: 280, height: 150)
                    .overlay(alignment: .bottom) {
                        if entry.duration > 0 {
                            ProgressView(value: entry.fraction).progressViewStyle(.linear).tint(appearance.accent)
                                .padding(.horizontal, 12).padding(.bottom, 10)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(hovering ? appearance.accent : .clear, lineWidth: 2)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.anime.name).font(.ui(14, .semibold)).lineLimit(1)
                    Text(entry.position > 0 ? "Episode \(entry.episode) · \(Int(entry.fraction * 100))%" : "Up next · Episode \(entry.episode)")
                        .font(.ui(12)).foregroundStyle(Color.text2).lineLimit(1)
                }
            }
            .frame(width: 280, alignment: .leading)
        }
        .buttonStyle(PressFeedback())
        .onHover { hovering = $0 }
        .help(entry.anime.name)
        .accessibilityLabel("\(entry.anime.name), episode \(entry.episode)")
    }
}

struct WatchButton: View {
    let library: Library
    let anime: Anime
    var fallbackCount: Int? = nil
    var fill = false

    var body: some View {
        let state = library.watchState(for: anime, fallbackCount: fallbackCount)
        Button { library.watch(anime) } label: {
            Label(state.label, systemImage: state.symbol).frame(maxWidth: fill ? .infinity : nil).frame(minWidth: 132)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(state.playableEpisode == nil)
        .accessibilityLabel(state.label)
    }
}

struct PressFeedback: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.68 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .animation(reduceMotion ? nil : .smooth(duration: 0.14), value: configuration.isPressed)
    }
}

struct Backdrop: View {
    let anime: Anime

    var body: some View {
        Artwork(url: anime.bannerImage ?? anime.coverImage.extraLarge)
            .overlay {
                LinearGradient(colors: [.black.opacity(0.48), .clear, .cinema], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [.black.opacity(0.58), .clear], startPoint: .leading, endPoint: .trailing)
            }
    }
}

struct Artwork: View {
    let url: URL?

    var body: some View {
        Color.cell
            .overlay {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if phase.error != nil || url == nil {
                        Image(systemName: "photo").font(.ui(18)).foregroundStyle(Color.text3)
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A 2:3 poster with a one-line title and a quiet subtitle.
struct Poster: View {
    @Environment(Appearance.self) private var appearance
    let anime: Anime
    var subtitle: String?
    let action: () -> Void
    @State private var hovering = false

    init(anime: Anime, subtitle: String? = nil, action: @escaping () -> Void) {
        self.anime = anime
        self.subtitle = subtitle
        self.action = action
    }

    var body: some View {
        let detail = subtitle ?? anime.shortMetadata
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Artwork(url: anime.coverImage.large)
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                            .stroke(hovering ? appearance.accent : .white.opacity(0.06), lineWidth: hovering ? 2 : 1)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(anime.name).font(.ui(13, .medium)).lineLimit(1)
                    Text(detail.isEmpty ? " " : detail).font(.ui(12)).foregroundStyle(Color.text2).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .help(anime.name)
        .accessibilityLabel(detail.isEmpty ? anime.name : "\(anime.name), \(detail)")
    }
}

struct Failure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        EmptyState(symbol: "wifi.exclamationmark", title: message, message: "Check your connection and try again.") {
            Button("Retry", action: retry).buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
