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

struct ModuleBrowser: View {
    @Bindable var modules: Modules
    @State private var filter = ""
    @State private var pending: ModuleCatalogEntry?
    @State private var removing: InstalledModule?
    @State private var adding = false
    @State private var customName = ""
    @State private var customURL = ""
    @State private var tab = "Installed"
    @State private var enabledOnly = false
    @State private var stream = "All"
    @State private var quality = "All"
    @State private var testTitle = "Hyouge Mono"
    @State private var catalogURL = ""
    @State private var addingCatalog = false
    @State private var installingCatalog = false
    @State private var installingBatch = false
    @State private var removingCatalog: URL?
    @State private var filtersOpen = false

    private var installed: [InstalledModule] {
        modules.installed.filter { (!enabledOnly || $0.enabled) && (filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter)) }
    }

    private var catalog: [ModuleCatalogEntry] {
        modules.catalog.filter {
            (filter.isEmpty || $0.sourceName.localizedCaseInsensitiveContains(filter)) &&
            (stream == "All" || $0.streamType?.uppercased() == stream) &&
            (quality == "All" || $0.quality == quality)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(modules.adult ? "Adult modules" : "Modules").font(.ui(28, .bold))
                    Spacer()
                    if modules.loading { ProgressView().controlSize(.small) }
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await modules.load() } }
                        .buttonStyle(.glass).disabled(modules.loading)
                }
                HStack {
                    TextField("Search sources", text: $filter)
                        .textFieldStyle(.plain).padding(.horizontal, 14).frame(height: 36)
                        .background(Color.cell, in: Capsule())
                    Button("Filters", systemImage: "slider.horizontal.3") { filtersOpen.toggle() }
                        .popover(isPresented: $filtersOpen) {
                            Form {
                                Toggle("Enabled only", isOn: $enabledOnly)
                                Picker("Stream", selection: $stream) {
                                    ForEach(["All", "HLS", "MP4"], id: \.self) { Text($0) }
                                }
                                Picker("Quality", selection: $quality) {
                                    ForEach(["All", "2160p", "1080p", "720p", "480p"], id: \.self) { Text($0) }
                                }
                                TextField("Test title", text: $testTitle)
                                Button("Clear filters") { enabledOnly = false; stream = "All"; quality = "All" }
                            }.padding(20).frame(width: 300)
                        }
                }
                Picker("Modules", selection: $tab) {
                    Text("Installed (\(modules.installed.count))").tag("Installed")
                    Text("Browse (\(modules.catalog.count))").tag("Browse")
                    if !modules.adult { Text("Health").tag("Health") }
                }.pickerStyle(.segmented).labelsHidden()
                if !modules.loading && !modules.unavailableCatalogs.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Couldn’t reach " + modules.unavailableCatalogs.compactMap(\.host).joined(separator: ", "))
                                .font(.ui(14, .semibold))
                            if !modules.adult {
                                Text("Browse shows backup sources and any available catalogs.").foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button("Retry") { Task { await modules.load() } }.buttonStyle(.glass)
                        Button("Add catalog") { addingCatalog = true }.buttonStyle(.glass)
                    }.padding(14).background(Color.cell, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
                }
                if tab != "Browse" {
                    if installed.isEmpty {
                        Text("No matching modules.").foregroundStyle(.secondary)
                        Button("Browse modules") { tab = "Browse" }
                    }
                    ForEach(installed, id: \.id) { module in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(module.name)
                                if tab == "Health", let health = ModuleHealth.shared.snapshot(module.id),
                                   let attempts = health["attempts"] as? Int, let successes = health["successes"] as? Int {
                                    Text("\(successes) of \(attempts) recent checks found a source")
                                        .foregroundStyle(.secondary).font(.ui(12))
                                }
                            }
                            Spacer()
                            if tab == "Installed" {
                                Toggle("Enabled", isOn: Binding(get: { module.enabled }, set: { _ in modules.change(module) }))
                                    .toggleStyle(.switch)
                                Button("Move up", systemImage: "arrow.up") { modules.move(module, by: -1) }
                                    .labelStyle(.iconOnly).disabled(module.id == modules.installed.first?.id)
                                Button("Move down", systemImage: "arrow.down") { modules.move(module, by: 1) }
                                    .labelStyle(.iconOnly).disabled(module.id == modules.installed.last?.id)
                                Button("Remove") { removing = module }
                            }
                            if !modules.adult {
                                Button(modules.testing == module.id ? "Testing…" : "Test") {
                                    Task { await modules.test(module, query: testTitle) }
                                }.disabled(modules.testing != nil || !module.enabled || testTitle.isEmpty)
                            }
                        }
                        .padding(14)
                        .background(Color.cell, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                } else {
                HStack {
                    Button("Add catalog") { addingCatalog = true }
                    if modules.adult {
                        Button("Install Saizen catalog") { installingCatalog = true }
                            .disabled(modules.installing != nil)
                    }
                    Spacer()
                    if catalog.count > 1 {
                        Button("Install missing") { installingBatch = true }
                            .disabled(modules.installing != nil || missing.isEmpty)
                    }
                    Button("Add URL", systemImage: "plus") { adding = true }
                        .disabled(modules.installing != nil)
                }
                ForEach(modules.extra, id: \.self) { url in
                    HStack {
                        Text(url.absoluteString).lineLimit(1)
                        Spacer()
                        Button("Remove catalog") { removingCatalog = url }
                    }
                }
                if modules.loading {
                    ProgressView().frame(maxWidth: .infinity)
                }
                if !modules.loading && catalog.isEmpty {
                    Text("No matching modules.").foregroundStyle(.secondary)
                }
                ForEach(catalog, id: \.id) { entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.sourceName).font(.ui(15, .semibold))
                            Text([entry.streamType, URL(string: entry.scriptUrl)?.host].compactMap { $0 }.joined(separator: " · "))
                                .font(.ui(12)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if modules.installing == entry.id {
                            ProgressView().controlSize(.small)
                        } else if modules.installed.contains(where: { $0.id == entry.id }) {
                            Button("Update") { pending = entry }.disabled(modules.installing != nil)
                        } else {
                            Button("Install") { pending = entry }.disabled(modules.installing != nil)
                        }
                    }
                    .padding(.vertical, 6)
                    Divider()
                }
                }
            }
            .frame(maxWidth: Metrics.readable, alignment: .leading)
            .padding(.horizontal, Metrics.margin)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 96)
        .background(Color.cinema)
        .task {
            if modules.installed.isEmpty { tab = "Browse" }
            if modules.catalog.isEmpty { await modules.load() }
        }
        .alert("Add catalog", isPresented: $addingCatalog) {
            TextField("HTTPS catalog URL", text: $catalogURL)
            Button("Add") {
                if let url = URL(string: catalogURL) { Task { await modules.addCatalog(url) } }
            }.disabled(URL(string: catalogURL)?.scheme != "https")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(modules.adult ? "This installs active adult scripts from the catalog. Only use a catalog you trust." : "Add sources to Browse for review.")
        }
        .alert("Install Saizen catalog?", isPresented: $installingCatalog) {
            Button("Install") { Task { await modules.addCatalog(ModuleLibraryClient.publicCatalog) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This installs active adult scripts from \(ModuleLibraryClient.publicCatalog.absoluteString).")
        }
        .alert("Install missing sources?", isPresented: $installingBatch) {
            Button("Install") { Task { await modules.install(missing) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only install scripts you trust.\n" + missing.map { "\($0.sourceName) · \($0.scriptUrl)" }.joined(separator: "\n"))
        }
        .alert("Remove catalog?", isPresented: Binding(get: { removingCatalog != nil }, set: { if !$0 { removingCatalog = nil } }), presenting: removingCatalog) { url in
            Button("Remove", role: .destructive) { Task { await modules.removeCatalog(url) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Module test", isPresented: Binding(get: { modules.testResult != nil }, set: { if !$0 { modules.testResult = nil } })) {
            Button("OK") {}
        } message: { Text(modules.testResult ?? "") }
        .sheet(isPresented: $adding) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Add a module").font(.ui(22, .bold))
                TextField("Name", text: $customName)
                TextField("HTTPS script URL", text: $customURL)
                Text("This module runs JavaScript. Only install code you trust.")
                    .foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Cancel") { adding = false }.keyboardShortcut(.cancelAction)
                    Button("Install") {
                        guard let url = URL(string: customURL.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
                        adding = false
                        Task { await modules.installCustom(url: url, name: customName) }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              URL(string: customURL)?.scheme?.lowercased() != "https" || URL(string: customURL)?.host == nil)
                }
            }
            .padding(24)
            .frame(width: 440)
        }
        .alert("Install \(pending?.sourceName ?? "module")?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { entry in
            Button("Install") { Task { await modules.install([entry]) } }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text("This module runs JavaScript from \(entry.scriptUrl). Only install code you trust.")
        }
        .alert("Remove \(removing?.name ?? "module")?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { module in
            Button("Remove", role: .destructive) { modules.change(module, remove: true) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Modules", isPresented: Binding(
            get: { modules.error != nil }, set: { if !$0 { modules.error = nil } }
        )) {
            Button("OK") {}
        } message: { Text(modules.error ?? "") }
    }

    private var missing: [ModuleCatalogEntry] {
        let ids = Set(modules.installed.map(\.id))
        return catalog.filter { !ids.contains($0.id) }
    }
}
