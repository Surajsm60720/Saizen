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
            }
            if let person = library.person {
                PersonProfile(library: library, person: person).id(person.id)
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
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: library.downloads.notice)
        .font(.bodyText(16))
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
            if library.trending.isEmpty || library.fallback { await library.loadHome() }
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
                Text("Saizen").font(.heading(library.adultMode ? 19 : 24)).shadow(radius: 6)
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
                            .font(.bodyText(16).bold())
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
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if !library.trending.isEmpty {
                    hero
                } else if library.homeError {
                    Failure(message: "Couldn’t load Home.") { library.homeReload += 1 }
                        .frame(height: 290)
                } else {
                    ProgressView().frame(maxWidth: .infinity).frame(height: 290)
                }
                if library.fallback {
                    HStack {
                        Text("Using MyAnimeList catalog").foregroundStyle(.secondary)
                        Button("Retry AniList") { library.homeReload += 1 }
                    }.padding(.horizontal, 32)
                }
                let resume = library.continueWatching
                if showHistory && !resume.isEmpty {
                    Text(library.incognito ? "This session" : "Continue Watching").font(.heading(22)).padding(.horizontal, 32)
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 16) {
                            ForEach(resume) { entry in
                                Button { library.watch(entry.anime, episode: entry.episode) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Artwork(url: entry.anime.bannerImage ?? entry.anime.coverImage.large)
                                            .frame(width: 248, height: 132)
                                            .overlay(alignment: .bottom) {
                                                if entry.duration > 0 {
                                                    ProgressView(value: entry.fraction).progressViewStyle(.linear)
                                                }
                                            }
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                        Text(entry.anime.name).font(.bodyText(17).bold()).lineLimit(1)
                                        Text(entry.position > 0 ? "Episode \(entry.episode) · \(Int(entry.fraction * 100))%" : "Up next · Episode \(entry.episode)")
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(width: 248, alignment: .leading)
                                }
                                .contextMenu {
                                    Button("Remove from Continue Watching") { library.activeHistory.remove(entry) }
                                }
                            }
                        }
                        .padding(.horizontal, 32)
                    }
                    .scrollIndicators(.hidden)
                }
                if !library.incognito {
                    ForEach(library.collections.lists) { list in
                        rail(list.name, items: list.items)
                    }
                    if !showHistory { rail("Watching", items: library.trackers.watching) }
                }
                rail("Trending now", items: library.trending, sort: "TRENDING_DESC")
                rail("Popular this season", items: library.popular, sort: "POPULARITY_DESC")
                rail("Top rated", items: library.topRated, sort: "SCORE_DESC")
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .buttonStyle(PressFeedback())

    }

    private var hero: some View {
        let slides = Array(library.trending.filter { $0.bannerImage != nil }.prefix(8))
        let items = slides.isEmpty ? Array(library.trending.prefix(8)) : slides
        let featured = items[slide % items.count]
        let running = !paused && !reduceMotion && scenePhase == .active && library.detail == nil
        return GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                Backdrop(anime: featured).id(featured.id).transition(.opacity)
                VStack(alignment: .leading, spacing: 12) {
                    Text(featured.name).font(.heading(36)).shadow(color: .black, radius: 8).lineLimit(2).minimumScaleFactor(0.7)
                        .frame(maxWidth: proxy.size.width * 0.68, alignment: .leading)
                    Text(featured.metadata).font(.bodyText(17)).foregroundStyle(.white.opacity(0.85))
                    HStack(spacing: 12) {
                        WatchButton(library: library, anime: featured)
                        Button("Details") { library.detail = featured }
                            .buttonStyle(.glass)
                    }
                    .padding(.top, 4)
                    HStack(spacing: 6) {
                        ForEach(items.indices, id: \.self) { index in
                            Button {
                                slide = index
                                paused = true
                            } label: {
                                Capsule().fill(index == slide ? appearance.accent : .white.opacity(0.4))
                                    .frame(width: 25, height: 4).frame(height: 24).contentShape(Rectangle())
                            }
                            .accessibilityLabel(items[index].name)
                        }
                        Spacer()
                        if !reduceMotion {
                            Button { paused.toggle() } label: {
                                Image(systemName: paused ? "play.fill" : "pause.fill").frame(width: 32, height: 28)
                            }
                            .accessibilityLabel(paused ? "Play slideshow" : "Pause slideshow")
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 32)
            }
            .task(id: running) {
                guard running else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(6.5)) } catch { return }
                    slide = (slide + 1) % items.count
                }
            }
        }
        .frame(height: 410)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: featured.id)
    }

    @ViewBuilder private func rail(_ title: String, items: [Anime], sort: String? = nil) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(title).font(.heading(22))
                    Spacer()
                    if let sort {
                        Button("View more", systemImage: "chevron.right") {
                            var filters = SearchFilters()
                            filters.sort = sort
                            if title == "Popular this season" { filters.useCurrentSeason() }
                            library.browse(filters)
                        }.foregroundStyle(appearance.accent)
                    }
                }.padding(.horizontal, 32)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(items) { anime in
                            Poster(anime: anime) { library.detail = anime }
                                .frame(width: 158, alignment: .top)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 32)
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

struct WatchButton: View {
    let library: Library
    let anime: Anime

    var body: some View {
        let title = library.resumeEpisode(anime).map { "Continue EP \($0)" } ?? "Watch"
        Button { library.watch(anime) } label: {
            Label(title, systemImage: "play.fill")
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .font(.bodyText(17).bold())
        .disabled(anime.episodeCount == 0)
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
        Color(white: 0.12)
            .overlay {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if phase.error != nil {
                        Image(systemName: "film").foregroundStyle(.secondary)
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

struct Poster: View {
    @Environment(Appearance.self) private var appearance
    let anime: Anime
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                Artwork(url: anime.coverImage.large)
                    .aspectRatio(0.69, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .overlay {
                        RoundedRectangle(cornerRadius: 13).stroke(hovering ? appearance.accent : .clear, lineWidth: 2)
                    }
                Text(anime.name).font(.bodyText(17).bold()).lineLimit(2, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(PressFeedback())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .help(anime.name)
    }
}

struct Failure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text(message)
            Button("Retry", action: retry).buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
