import SwiftUI

private struct SearchRequest: Equatable {
    let query: String
    let filters: SearchFilters
    let reload: Int
}

struct Search: View {
    @Bindable var library: Library
    @FocusState private var focused: Bool
    @State private var filtering = false
    @Environment(Appearance.self) private var appearance

    private var visible: [Anime] {
        let source = library.query.isEmpty && !library.filters.active ? library.trending : library.results
        guard !library.incognito, library.filters.membership != "Any" else { return source }
        let include = library.filters.membership == "In my list"
        return source.filter { library.trackers.contains($0) == include }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.text2)
                    TextField("Search anime", text: $library.query)
                        .textFieldStyle(.plain)
                        .font(.ui(15))
                        .focused($focused)
                    if !library.query.isEmpty {
                        Button("Clear", systemImage: "xmark.circle.fill") { library.query = "" }
                            .labelStyle(.iconOnly).buttonStyle(PressFeedback()).foregroundStyle(Color.text2)
                    }
                }
                .padding(.horizontal, 14).frame(height: 40)
                .background(Color.cell, in: Capsule())
                .overlay { Capsule().stroke(focused ? appearance.accent.opacity(0.6) : .clear, lineWidth: 1.5) }
                Button("Filters", systemImage: "line.3.horizontal.decrease") { filtering = true }
                    .labelStyle(.iconOnly).buttonStyle(RoundIconButtonStyle())
                    .foregroundStyle(library.filters.active ? appearance.accent : .white)
                    .help("Filters")
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, Metrics.margin)
            if library.filters.active {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(library.filters.genres.sorted(), id: \.self) { genre in
                            chip(genre) { library.filters.genres.remove(genre) }
                        }
                        if let year = library.filters.year { chip(String(year)) { library.filters.year = nil } }
                        if let season = library.filters.season { chip(season.capitalized) { library.filters.season = nil } }
                        if let format = library.filters.format { chip(Anime.formatLabel(format)) { library.filters.format = nil } }
                        if let status = library.filters.status {
                            chip(status.replacingOccurrences(of: "_", with: " ").capitalized) { library.filters.status = nil }
                        }
                        if library.filters.sort != "SEARCH_MATCH",
                           let sort = SearchFilters.sorts.first(where: { $0.0 == library.filters.sort }) {
                            chip(sort.1) { library.filters.sort = "SEARCH_MATCH" }
                        }
                        if library.filters.membership != "Any" { chip(library.filters.membership) { library.filters.membership = "Any" } }
                        Button("Clear filters") { library.filters = SearchFilters() }
                            .buttonStyle(PressFeedback()).font(.ui(13)).foregroundStyle(Color.text2).padding(.leading, 4)
                    }.padding(.horizontal, Metrics.margin)
                }.scrollIndicators(.hidden)
            }
            if library.searchFallback || (library.query.isEmpty && !library.filters.active && library.fallback) {
                Text("Showing MyAnimeList while AniList is unavailable.").font(.ui(13)).foregroundStyle(Color.text2)
                    .padding(.horizontal, Metrics.margin)
            }
            if library.searching && library.results.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel("Searching")
            } else if library.searchError {
                Failure(message: "Couldn’t search AniList.") { library.searchReload += 1 }
            } else if visible.isEmpty && !library.hasMore {
                EmptyState(symbol: "magnifyingglass", title: "No results", message: "Try another title or change your filters.")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    SectionHeader(title: library.query.isEmpty && !library.filters.active ? "Trending now" : "Results")
                        .padding(.horizontal, Metrics.margin).padding(.top, 8).padding(.bottom, 12)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 180), spacing: 16, alignment: .top)], spacing: 22) {
                        ForEach(visible) { anime in
                            Poster(anime: anime) { library.detail = anime }
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 32)
                    if library.hasMore {
                        Button(library.searching ? "Loading…" : "Load more") {
                            Task { await library.search(more: true) }
                        }.buttonStyle(.bordered).controlSize(.large).disabled(library.searching).padding(.bottom, 24)
                    }
                }
            }
        }
        .padding(.top, 96)
        .background(Color.cinema)
        .onChange(of: library.searchFocus, initial: true) { focused = true }
        .onChange(of: library.detail) { focused = library.detail == nil }
        .sheet(isPresented: $filtering) {
            FilterSheet(draft: library.filters, signedIn: library.trackers.connected && !library.incognito) { library.filters = $0 }
        }
        .task(id: SearchRequest(query: library.query, filters: library.filters, reload: library.searchReload)) {
            await library.search()
        }
    }

    private func chip(_ label: String, remove: @escaping () -> Void) -> some View {
        Chip(title: label, selected: true, symbol: "xmark", action: remove)
            .accessibilityLabel("Remove \(label)")
    }
}
