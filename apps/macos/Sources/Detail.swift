import SwiftUI

struct Detail: View {
    let library: Library
    let anime: Anime
    @Environment(Appearance.self) private var appearance
    @State private var episode = 1
    @State private var editing = false
    @State private var batch = false
    @State private var sourceEpisode: Int?
    @State private var info: TitleInfo?
    @State private var episodeInfo: EpisodeInfo?
    @State private var themes: ThemeNames.Themes?
    @State private var showAll = false
    @State private var copied = ""
    @State private var page = 0
    @State private var detailsFailed = false
    @State private var retry = 0

    private var count: Int? {
        anime.episodeCount ?? episodeInfo?.episodeCount
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(alignment: .top, spacing: 28) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        if let info {
                            Text(([info.status, info.source].compactMap { $0 } + info.studios.edges.map(\.node.name))
                                .map { $0.replacingOccurrences(of: "_", with: " ").capitalized }.joined(separator: "  ·  "))
                                .foregroundStyle(.secondary)
                        }
                        if !anime.synopsis.isEmpty {
                            Text(anime.synopsis).lineLimit(showAll ? nil : 5).lineSpacing(4)
                                .foregroundStyle(.white.opacity(0.85))
                            if anime.synopsis.count > 240 {
                                Button(showAll ? "Show less" : "Read more") { showAll.toggle() }
                                    .buttonStyle(PressFeedback()).foregroundStyle(appearance.accent)
                            }
                        }
                        if let themes, !themes.openings.isEmpty || !themes.endings.isEmpty {
                            Text("Opening & Ending").font(.heading(19))
                            songs(themes.openings, kind: "OP")
                            songs(themes.endings, kind: "ED")
                        }
                        if let info {
                            related("Source material", items: info.sourceMaterial)
                            ForEach(["Characters", "Voice actors", "Staff"], id: \.self) { group in
                                people(group, items: info.people(group))
                            }
                            related("More like this", items: info.recommendations.nodes.compactMap(\.mediaRecommendation).filter { !$0.isRestricted })
                            related("Watch order", items: info.watchOrder(anime))
                        } else if detailsFailed {
                            Button("Retry details") { retry += 1 }
                        } else if anime.id > 0 { ProgressView().controlSize(.small) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 24)
                }
                .frame(width: proxy.size.width * 0.49)
                episodes
            }
            .padding(.horizontal, 32)
            .padding(.top, 104)
        }
        .background {
            ZStack(alignment: .top) {
                Color.cinema
                Backdrop(anime: anime).frame(height: 400).opacity(0.42)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
        }
        .task(id: retry) {
            guard anime.id > 0 else { return }
            detailsFailed = false
            do { info = try await TitleInfo.load(anime.id) }
            catch { detailsFailed = true }
        }
        .task { if anime.id > 0 { episodeInfo = await EpisodeInfo.load(anime.id) } }
        .onChange(of: count) { page = 0 }
        .task { themes = await ThemeNames.load(anime.idMal) }
        .sheet(isPresented: $editing) {
            ListEditor(library: library, anime: anime, entry: library.trackers.entry(anime) ?? ListEntry())
        }
        .sheet(isPresented: $batch) { BatchSave(library: library, anime: anime, count: count ?? 1) }
        .sheet(isPresented: Binding(get: { sourceEpisode != nil }, set: { if !$0 { sourceEpisode = nil } })) {
            if let sourceEpisode { SourcePicker(library: library, anime: anime, episode: sourceEpisode) }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 18) {
            Artwork(url: anime.coverImage.extraLarge ?? anime.coverImage.large)
                .frame(width: 130, height: 188)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 10) {
                Text(anime.name).font(.heading(25)).fixedSize(horizontal: false, vertical: true)
                Text(anime.metadata).foregroundStyle(.white.opacity(0.85))
                WatchButton(library: library, anime: anime)
                if !library.incognito {
                    Button(library.trackers.canEdit(anime) ? "Edit list" : "Connect accounts", systemImage: "person.crop.circle") {
                        if library.trackers.canEdit(anime) { editing = true } else {
                            library.preferencesPane = .accounts
                            library.navigate(.settings)
                        }
                    }.buttonStyle(PressFeedback())
                    CollectionMenu(collections: library.collections, anime: anime)
                }
            }
        }
    }

    private var episodes: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Episodes").font(.heading(21))
                Spacer()
                if let count, count > 0 {
                    Button("Save", systemImage: "arrow.down.circle") { batch = true }
                        .disabled(library.downloads.resolving)
                }
            }
            if !library.incognito {
                Toggle("Save next episode", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: "autoSave.\(anime.id)") },
                    set: { UserDefaults.standard.set($0, forKey: "autoSave.\(anime.id)") }
                )).toggleStyle(.switch)
            }
            if library.downloads.resolving {
                HStack { ProgressView().controlSize(.small); Text(library.downloads.status) }
            }
            if count == 0 {
                Text("No episodes available yet.")
            } else if let count {
                if count > 50 {
                    Picker("Episodes", selection: $page) {
                        ForEach(0...((count - 1) / 50), id: \.self) { page in
                            Text("\(page * 50 + 1)–\(min(count, page * 50 + 50))").tag(page)
                        }
                    }.labelsHidden()
                }
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(Array(1...count).dropFirst(page * 50).prefix(50), id: \.self) { number in
                            row(number)
                        }
                    }
                }
                .id(page)
            } else {
                Stepper("Episode \(episode)", value: $episode, in: 1...9999)
                row(episode)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ number: Int) -> some View {
        let meta = episodeInfo?.episodes[String(number)]
        let progress = library.activeHistory.checkpoint(for: anime)
        let job = library.downloads.visible(incognito: library.incognito).first { $0.mediaId == anime.id && $0.episode == number }
        let watched = library.activeHistory.watched[anime.id]?.contains(number) == true ||
            (!library.incognito && (library.trackers.entry(anime)?.progress ?? 0) >= number)
        return HStack(spacing: 10) {
            Button { library.watch(anime, episode: number) } label: {
                HStack(spacing: 12) {
                    if let image = meta?.image {
                        Artwork(url: image).frame(width: 82, height: 48).clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(meta?.name.map { "\(number) · \($0)" } ?? "Episode \(number)").bold().lineLimit(2)
                        if let job {
                            Text(job.status == "completed" ? "Saved" : "In queue").foregroundStyle(.secondary)
                        } else if progress?.episode == number, let progress {
                            Text(progress.position > 0 ? "\(Int(ceil((progress.duration - progress.position) / 60))) min left" : "Continue")
                                .foregroundStyle(appearance.accent)
                        } else if watched {
                            Text("Watched").foregroundStyle(.secondary)
                        } else if let runtime = meta?.runtime {
                            Text("\(runtime) min").foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "play.fill").foregroundStyle(appearance.accent)
                }.contentShape(Rectangle())
            }
            Menu {
                Button("Choose source") { sourceEpisode = number }
                Button("Save episode") { library.downloads.save(anime, episodes: [number], incognito: library.incognito) }
                    .disabled(job != nil || library.downloads.resolving)
                Button("Mark watched") { library.activeHistory.markWatched(anime, episode: number) }.disabled(watched)
            } label: { Image(systemName: "ellipsis").frame(width: 28, height: 34) }
                .menuIndicator(.hidden).fixedSize().accessibilityLabel("Episode \(number) options")
        }
        .buttonStyle(PressFeedback())
        .padding(12)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
        .help(meta?.overview ?? "Episode \(number)")
    }

    private func songs(_ titles: [String], kind: String) -> some View {
        ForEach(titles, id: \.self) { title in
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(title, forType: .string)
                copied = title
            } label: {
                HStack {
                    Text(kind).foregroundStyle(appearance.accent)
                    Text(title).lineLimit(2)
                    Spacer()
                    Image(systemName: copied == title ? "checkmark" : "doc.on.doc")
                }
            }.buttonStyle(PressFeedback()).help("Copy song name")
        }
    }

    @ViewBuilder private func people(_ title: String, items: [Person]) -> some View {
        if !items.isEmpty {
            Text(title).font(.heading(19))
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items) { person in
                        PersonCard(person: person) { library.openPerson(person) }
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private func related(_ title: String, items: [Anime]) -> some View {
        if !items.isEmpty && !(items.count == 1 && items.first?.id == anime.id) {
            Text(title).font(.heading(19))
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top) {
                    ForEach(items) { item in
                        Poster(anime: item) { if item.id != anime.id { library.open(item) } }.frame(width: 120)
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }
}
