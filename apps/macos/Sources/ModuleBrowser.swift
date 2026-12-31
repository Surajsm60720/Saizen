import SwiftUI

extension ModuleCatalogEntry {
    /// "English (SUB/DUB)" → "English".
    var baseLanguage: String? {
        guard let language else { return nil }
        let base = language.split(separator: "(").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return base.isEmpty ? nil : base
    }

    /// "English (SUB/DUB)" → "English, sub and dub".
    var languageLabel: String? {
        guard let base = baseLanguage else { return nil }
        guard let language, let open = language.firstIndex(of: "("), let close = language.lastIndex(of: ")"), open < close else { return base }
        let parts = language[language.index(after: open)..<close].uppercased()
            .split(whereSeparator: { "/,&+ ".contains($0) }).map(String.init)
        let sub = parts.contains("SUB"), dub = parts.contains("DUB")
        if sub && dub { return base + ", sub and dub" }
        if sub { return base + ", subtitled" }
        if dub { return base + ", dubbed" }
        return language.trimmingCharacters(in: .whitespaces)
    }

    var isWorking: Bool { health?.lowercased() == "working" }
    var isEnglish: Bool { baseLanguage?.lowercased().hasPrefix("english") == true }

    /// "HLS/MP4" → "HLS or MP4".
    var streamLabel: String? {
        guard let raw = streamType?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        return raw.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces).uppercased() }.joined(separator: " or ")
    }

    func matches(stream: String) -> Bool {
        stream == "All" || streamType?.uppercased().contains(stream) == true
    }
}

struct ModuleBrowser: View {
    enum Tab: String { case installed = "Installed", browse = "Browse", health = "Health" }

    @Bindable var modules: Modules
    @Environment(Appearance.self) private var appearance
    @State private var tab = Tab.installed
    @State private var filter = ""
    @State private var enabledOnly = false
    @State private var workingOnly = false
    @State private var language = "All"
    @State private var stream = "All"
    @State private var quality = "All"
    @State private var filtersOpen = false
    @AppStorage("moduleTestTitle") private var testTitle = "Frieren: Beyond Journey's End"
    @AppStorage("adultTestTitle") private var adultTestTitle = "Overflow"
    @State private var selected: Set<String> = []
    @State private var confirmingInstall = false
    @State private var updating: ModuleCatalogEntry?
    @State private var removing: InstalledModule?
    @State private var reordering = false
    @State private var addingURL = false
    @State private var catalogsOpen = false

    private var installed: [InstalledModule] {
        modules.installed.filter {
            (!enabledOnly || $0.enabled) && (filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter))
        }
    }

    private var installedIDs: Set<String> { Set(modules.installed.map(\.id)) }

    /// English and working sources first, then the rest by name. Nothing is hidden by the order.
    private var catalog: [ModuleCatalogEntry] {
        modules.catalog.filter {
            (filter.isEmpty || $0.sourceName.localizedCaseInsensitiveContains(filter)) &&
            (language == "All" || $0.baseLanguage == language) &&
            $0.matches(stream: stream) &&
            (quality == "All" || $0.quality == quality) &&
            (!workingOnly || $0.isWorking)
        }
        .sorted {
            if $0.isEnglish != $1.isEnglish { return $0.isEnglish }
            if $0.isWorking != $1.isWorking { return $0.isWorking }
            return $0.sourceName.localizedStandardCompare($1.sourceName) == .orderedAscending
        }
    }

    private var languages: [String] {
        var counts: [String: Int] = [:]
        for entry in modules.catalog { if let base = entry.baseLanguage { counts[base, default: 0] += 1 } }
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    private var qualities: [String] {
        Array(Set(modules.catalog.compactMap(\.quality).filter { !$0.isEmpty }))
            .sorted { StreamResolver.parseQuality($0) > StreamResolver.parseQuality($1) }
    }

    private var filtersActive: Bool { enabledOnly || workingOnly || stream != "All" || quality != "All" }

    private var selection: [ModuleCatalogEntry] {
        modules.catalog.filter { selected.contains($0.id) && !installedIDs.contains($0.id) }
            .sorted { $0.sourceName.localizedStandardCompare($1.sourceName) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if filtersActive { activeFilters }
                Picker("Modules", selection: $tab) {
                    Text("Installed").tag(Tab.installed)
                    Text("Browse").tag(Tab.browse)
                    if !modules.adult { Text("Health").tag(Tab.health) }
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.large)
                .fixedSize()
                .accessibilityLabel("Modules section")
                if !modules.loading && !modules.unavailableCatalogs.isEmpty { unreachable }
                switch tab {
                case .installed: installedList
                case .browse: browse
                case .health: health
                }
            }
            .frame(maxWidth: Metrics.readable, alignment: .leading)
            .padding(.horizontal, Metrics.margin)
            .padding(.bottom, selection.isEmpty ? 32 : 110)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 96)
        .background(Color.cinema)
        .overlay(alignment: .bottom) {
            if tab == .browse && (!selection.isEmpty || modules.installing != nil) { installBar }
        }
        .task {
            if modules.installed.isEmpty { tab = .browse }
            if modules.catalog.isEmpty { await modules.load() }
        }
        .onChange(of: modules.installed.map(\.id)) { selected.subtract(installedIDs) }
        .alert(installTitle, isPresented: $confirmingInstall) {
            Button("Install") {
                let entries = selection
                Task { await modules.install(entries); selected.removeAll() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(selection.map(\.sourceName).joined(separator: ", ") +
                 "\n\nEach source runs a script from its catalog. Only install sources you trust.")
        }
        .alert("Update \(updating?.sourceName ?? "source")?", isPresented: Binding(
            get: { updating != nil }, set: { if !$0 { updating = nil } }
        ), presenting: updating) { entry in
            Button("Update") { Task { await modules.install([entry]) } }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text("Downloads the latest script from \(URL(string: entry.scriptUrl)?.host ?? "its catalog").")
        }
        .alert("Remove \(removing?.name ?? "source")?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { module in
            Button("Remove", role: .destructive) { modules.change(module, remove: true) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("You can install it again from Browse.") }
        .alert("Modules", isPresented: Binding(
            get: { modules.error != nil }, set: { if !$0 { modules.error = nil } }
        )) {
            Button("OK") {}
        } message: { Text(modules.error ?? "") }
        .sheet(isPresented: $addingURL) { AddModuleSheet(modules: modules) }
        .sheet(isPresented: $catalogsOpen) { CatalogSheet(modules: modules) }
    }

    private var installTitle: String {
        selection.count == 1 ? "Install \(selection[0].sourceName)?" : "Install \(selection.count) sources?"
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(modules.adult ? "Adult modules" : "Modules").font(.ui(28, .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if modules.loading { ProgressView().controlSize(.small).accessibilityLabel("Loading sources") }
                Button("Filters", systemImage: "line.3.horizontal.decrease") { filtersOpen.toggle() }
                    .labelStyle(.iconOnly).buttonStyle(RoundIconButtonStyle(size: 36))
                    .foregroundStyle(filtersActive ? appearance.accent : .white)
                    .help("Filters")
                    .popover(isPresented: $filtersOpen, arrowEdge: .bottom) { filterPanel }
                if tab == .browse {
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await modules.load() } }
                        .labelStyle(.iconOnly).buttonStyle(RoundIconButtonStyle(size: 36))
                        .disabled(modules.loading)
                        .keyboardShortcut("r", modifiers: .command)
                        .help("Refresh the list of sources (⌘R)")
                }
            }
            SearchField(prompt: "Search sources", text: $filter).frame(maxWidth: 560)
        }
    }

    private var activeFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if enabledOnly { removable("Enabled only") { enabledOnly = false } }
                if workingOnly { removable("Working only") { workingOnly = false } }
                if stream != "All" { removable(stream) { stream = "All" } }
                if quality != "All" { removable(quality) { quality = "All" } }
                Button("Clear filters") { clearFilters() }
                    .buttonStyle(PressFeedback()).font(.ui(13)).foregroundStyle(Color.text2).padding(.leading, 4)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func removable(_ title: String, remove: @escaping () -> Void) -> some View {
        Chip(title: title, selected: true, symbol: "xmark", action: remove).accessibilityLabel("Remove \(title)")
    }

    private func clearFilters() {
        enabledOnly = false; workingOnly = false; stream = "All"; quality = "All"
    }

    private var filterPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Filters").font(.ui(17, .semibold))
            GroupedSection(header: "Installed") {
                ToggleRow(title: "Enabled only", isOn: $enabledOnly)
            }
            GroupedSection(header: "Browse") {
                ToggleRow(title: "Working only", detail: "Passed the library’s check in the last day.", isOn: $workingOnly)
                GroupedRow(title: "Stream type") {
                    Picker("Stream type", selection: $stream) {
                        ForEach(["All", "HLS", "MP4"], id: \.self) { Text($0 == "All" ? "Any" : $0).tag($0) }
                    }.labelsHidden().fixedSize()
                }
                GroupedRow(title: "Quality") {
                    Picker("Quality", selection: $quality) {
                        Text("Any").tag("All")
                        ForEach(qualities, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
            HStack {
                Button("Reset") { clearFilters() }.disabled(!filtersActive)
                Spacer()
                Button("Done") { filtersOpen = false }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 340)
    }

    private var unreachable: some View {
        GroupedSection {
            GroupedRow(title: "Couldn’t reach " + modules.unavailableCatalogs.compactMap(\.host).joined(separator: ", "),
                       symbol: "wifi.exclamationmark",
                       detail: modules.adult ? "Check your connection and try again." : "Browse shows the sources that loaded.") {
                Button("Try again") { Task { await modules.load() } }.disabled(modules.loading)
            }
        }
    }

    // MARK: Installed

    @ViewBuilder private var installedList: some View {
        if installed.isEmpty {
            EmptyState(symbol: "shippingbox", title: modules.installed.isEmpty ? "Nothing installed yet" : "No matching sources",
                       message: modules.installed.isEmpty ? "Choose sources in Browse to start watching." : "Try another name or clear the filters.") {
                if modules.installed.isEmpty {
                    Button("Browse sources") { tab = .browse }.buttonStyle(PrimaryButtonStyle())
                } else {
                    Button("Clear filters") { filter = ""; clearFilters() }.buttonStyle(SecondaryButtonStyle())
                }
            }
        } else {
            testPanel
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Source order").font(.ui(13)).foregroundStyle(Color.text2).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(reordering ? "Done" : "Edit") { reordering.toggle() }
                        .buttonStyle(PressFeedback()).font(.ui(13, .semibold)).foregroundStyle(appearance.accent)
                        .accessibilityLabel(reordering ? "Done editing" : "Edit source order")
                }
                .padding(.horizontal, 16)
                GroupedSection(footer: modules.adult ? "Enable a source, then choose it in Adult." :
                                "Sources are tried from top to bottom. Turn off a source to skip it.") {
                    ForEach(installed, id: \.id) { module in installedRow(module) }
                }
            }
        }
    }

    // MARK: Testing

    private var title: Binding<String> { modules.adult ? $adultTestTitle : $testTitle }
    private var canTest: Bool {
        modules.testing.isEmpty && !title.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var testPanel: some View {
        let enabled = modules.installed.filter(\.enabled)
        return GroupedSection(footer: modules.adult ? "Searches each source for this title." :
                                "Looks for this title on each source and tries to open episode 1.") {
            GroupedRow(title: "Test with") {
                TextField("Title", text: title).textFieldStyle(.plain).multilineTextAlignment(.trailing)
                    .frame(maxWidth: 300).accessibilityLabel("Test title")
                    .onSubmit { test(enabled) }
                if modules.testing.isEmpty {
                    Button("Test all") { test(enabled) }
                        .disabled(!canTest || enabled.isEmpty)
                        .keyboardShortcut("r", modifiers: .command)
                        .help("Test every source that’s on (⌘R)")
                } else {
                    Button("Stop") { modules.stopTesting() }
                }
            }
        }
    }

    @ViewBuilder private func testButton(_ module: InstalledModule) -> some View {
        if modules.testing.contains(module.id) {
            ProgressView().controlSize(.small).frame(width: 44).accessibilityLabel("Testing \(module.name)")
        } else {
            Button("Test") { test([module]) }
                .buttonStyle(.bordered).controlSize(.small)
                .disabled(!canTest)
                .accessibilityLabel("Test \(module.name)")
        }
    }

    private func resultLine(_ result: (ok: Bool, message: String)) -> some View {
        Label(result.message, systemImage: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .labelStyle(.titleAndIcon)
            .font(.ui(12)).foregroundStyle(result.ok ? Color.green : .orange)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func test(_ sources: [InstalledModule]) { modules.test(sources, query: title.wrappedValue) }

    private func installedRow(_ module: InstalledModule) -> some View {
        let index = modules.installed.firstIndex { $0.id == module.id } ?? 0
        let update = modules.catalog.first { $0.id == module.id }
        return VStack(spacing: 0) {
            installedControls(module, index: index, update: update)
            if let result = modules.results[module.id] {
                resultLine(result).padding(.horizontal, 16).padding(.bottom, 10)
            }
        }
        .contextMenu {
            Button("Test source") { test([module]) }.disabled(!canTest)
            Button("Move up") { modules.move(module, by: -1) }.disabled(index == 0)
            Button("Move down") { modules.move(module, by: 1) }.disabled(index == modules.installed.count - 1)
            Button("Remove…", role: .destructive) { removing = module }
        }
    }

    private func installedControls(_ module: InstalledModule, index: Int, update: ModuleCatalogEntry?) -> some View {
        GroupedRow(title: module.name, detail: installedDetail(module, priority: index + 1)) {
            if reordering {
                Button("Move up", systemImage: "chevron.up") { modules.move(module, by: -1) }
                    .disabled(index == 0)
                Button("Move down", systemImage: "chevron.down") { modules.move(module, by: 1) }
                    .disabled(index == modules.installed.count - 1)
                Button("Remove \(module.name)", systemImage: "minus.circle.fill") { removing = module }
                    .foregroundStyle(.red)
            } else {
                testButton(module)
                Menu {
                    if let update {
                        Button("Update", systemImage: "arrow.down.circle") { updating = update }
                            .disabled(modules.installing != nil)
                        Divider()
                    }
                    Button("Move up", systemImage: "chevron.up") { modules.move(module, by: -1) }.disabled(index == 0)
                    Button("Move down", systemImage: "chevron.down") { modules.move(module, by: 1) }
                        .disabled(index == modules.installed.count - 1)
                    Divider()
                    Button("Remove…", systemImage: "trash", role: .destructive) { removing = module }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
                .accessibilityLabel("More for \(module.name)")
                .help("Update, reorder or remove")
                Toggle("Enable \(module.name)", isOn: Binding(get: { module.enabled }, set: { _ in modules.change(module) }))
                    .labelsHidden().toggleStyle(.switch)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(PressFeedback())
    }

    private func installedDetail(_ module: InstalledModule, priority: Int) -> String {
        var lines = [[ "Priority \(priority)", URL(string: module.scriptUrl)?.host, module.enabled ? nil : "Off"]
            .compactMap { $0 }.joined(separator: " · ")]
        if modules.results[module.id] == nil, let recent = recentSummary(module.id) { lines.append(recent) }
        return lines.joined(separator: "\n")
    }

    private func recentSummary(_ id: String) -> String? {
        guard let health = ModuleHealth.shared.snapshot(id), let attempts = health["attempts"] as? Int,
              let successes = health["successes"] as? Int, attempts > 0 else { return nil }
        return "Opened a video in \(successes) of the last \(attempts) tries"
    }

    // MARK: Browse

    @ViewBuilder private var browse: some View {
        GroupedSection {
            Button { addingURL = true } label: {
                GroupedRow(title: "Add from URL", symbol: "link") { Chevron() }.contentShape(Rectangle())
            }
            .accessibilityLabel("Add from URL")
            Button { catalogsOpen = true } label: {
                GroupedRow(title: "Extra catalogs", symbol: "folder") {
                    if !modules.extra.isEmpty { Text("\(modules.extra.count)").foregroundStyle(Color.text2) }
                    Chevron()
                }.contentShape(Rectangle())
            }
            .accessibilityLabel("Extra catalogs")
        }
        .buttonStyle(PressFeedback())
        .disabled(modules.installing != nil)
        if languages.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Chip(title: "All languages", selected: language == "All") { language = "All" }
                    ForEach(languages, id: \.self) { item in
                        Chip(title: item, selected: language == item) { language = language == item ? "All" : item }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .accessibilityLabel("Language")
        }
        if modules.loading && modules.catalog.isEmpty {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Loading sources…").foregroundStyle(Color.text2)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 40)
        } else if modules.catalog.isEmpty {
            EmptyState(symbol: "wifi.exclamationmark", title: "Couldn’t load sources", message: "Check your connection and try again.") {
                Button("Try again") { Task { await modules.load() } }.buttonStyle(SecondaryButtonStyle())
            }
        } else if catalog.isEmpty {
            EmptyState(symbol: "magnifyingglass", title: "No matching sources", message: "Try another name, language or filter.") {
                Button("Clear filters") { filter = ""; language = "All"; clearFilters() }.buttonStyle(SecondaryButtonStyle())
            }
        } else {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Catalog").font(.ui(13)).foregroundStyle(Color.text2).accessibilityAddTraits(.isHeader)
                    if let checked = modules.checkedAt {
                        Text("Updated at \(checked.formatted(date: .omitted, time: .shortened))")
                            .font(.ui(13)).foregroundStyle(Color.text3)
                    }
                    Spacer()
                    Text(catalog.count == modules.catalog.count ? "\(catalog.count) sources" : "\(catalog.count) of \(modules.catalog.count)")
                        .font(.ui(13)).foregroundStyle(Color.text2).monospacedDigit()
                }
                .padding(.horizontal, 16)
                GroupedSection(footer: "English sources that passed the library’s daily check are listed first. Select sources, then install them together.") {
                    ForEach(catalog, id: \.id) { entry in catalogRow(entry) }
                }
            }
        }
    }

    private func catalogRow(_ entry: ModuleCatalogEntry) -> some View {
        let isInstalled = installedIDs.contains(entry.id)
        let isSelected = selected.contains(entry.id)
        let detail = [entry.languageLabel, entry.streamLabel, entry.quality].compactMap { $0 }.joined(separator: " · ")
        return Button {
            guard !isInstalled else { return }
            if isSelected { selected.remove(entry.id) } else { selected.insert(entry.id) }
        } label: {
            HStack(spacing: 12) {
                Group {
                    if modules.installing == entry.id {
                        ProgressView().controlSize(.small)
                    } else if isInstalled {
                        Image(systemName: "checkmark.circle").foregroundStyle(Color.text3)
                    } else {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? appearance.accent : Color.text3)
                    }
                }
                .font(.ui(20)).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.sourceName).font(.ui(14))
                    Text(detail.isEmpty ? "No details" : detail).font(.ui(12)).foregroundStyle(Color.text2)
                }
                Spacer(minLength: 12)
                if entry.health != nil {
                    HStack(spacing: 4) {
                        Image(systemName: entry.isWorking ? "checkmark.seal.fill" : "questionmark.circle")
                            .foregroundStyle(entry.isWorking ? Color.green : Color.text3)
                        Text(entry.isWorking ? "Working" : "Not checked").foregroundStyle(Color.text2)
                    }
                    .font(.ui(12))
                        .help(entry.isWorking ? "Passed the library’s check in the last day" : "Not checked in the last day")
                }
                if isInstalled {
                    Text("Installed").font(.ui(12)).foregroundStyle(Color.text2).frame(minWidth: 58, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .disabled(modules.installing != nil && !isInstalled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([entry.sourceName, detail, entry.health == nil ? nil : (entry.isWorking ? "Working" : "Not checked"),
                             isInstalled ? "Installed" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(isInstalled ? "" : isSelected ? "Removes from the sources to install" : "Adds to the sources to install")
    }

    private var installBar: some View {
        HStack(spacing: 14) {
            if let id = modules.installing {
                ProgressView().controlSize(.small)
                Text("Installing \(modules.catalog.first { $0.id == id }?.sourceName ?? "source")…").lineLimit(1)
            } else {
                Text(selection.count == 1 ? "1 source selected" : "\(selection.count) sources selected").monospacedDigit()
                Button("Clear") { selected.removeAll() }.buttonStyle(PressFeedback()).foregroundStyle(Color.text2)
                    .keyboardShortcut(.cancelAction)
                Button(selection.count == 1 ? "Install" : "Install \(selection.count)") { confirmingInstall = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .font(.ui(14))
        .padding(.leading, 20).padding(.trailing, 8).padding(.vertical, 8)
        .modifier(GlassChrome(radius: 28))
        .padding(.bottom, 24)
    }

    // MARK: Health

    @ViewBuilder private var health: some View {
        let rows = installed.map { ($0, ModuleHealth.shared.snapshot($0.id)) }
        if rows.isEmpty {
            EmptyState(symbol: "waveform.path.ecg", title: modules.installed.isEmpty ? "Nothing installed yet" : "No matching sources",
                       message: modules.installed.isEmpty ? "Install a source in Browse to test it here." : "Try another name or clear the filters.")
        } else {
            testPanel
            GroupedSection(header: "Playback checks", footer: "Each source keeps up to 20 recent checks on this Mac. A check passes when a video opens.") {
                ForEach(rows, id: \.0.id) { module, snapshot in
                    healthRow(module, snapshot)
                }
            }
        }
    }

    static func healthReasonLabel(last: String?, height: Int, incomplete: Bool) -> String {
        switch last {
        case nil:
            return "Not used yet"
        case "ready":
            let base = height > 0 ? "Last check opened at \(height)p" : "Last check opened a video"
            return incomplete ? "\(base) (partial)" : base
        case "timeout":
            return "Last check timed out before a video opened"
        case "no_match", "search_empty":
            return "Last check couldn’t match the title on this source"
        case "no_episode", "episodes_empty":
            return "Last check found the show, but not the episode"
        case "no_stream", "streams_empty":
            return "Last check returned no playable video link"
        case "probe_failed", "bad_stream":
            return "Last check got a video link that failed to open"
        case "script_error", "error":
            return "Last check hit a script error — try updating this source"
        default:
            return "Last check failed (\(last!.replacingOccurrences(of: "_", with: " ")))"
        }
    }

    private func healthRow(_ module: InstalledModule, _ snapshot: [String: Any]?) -> some View {
        let attempts = snapshot?["attempts"] as? Int ?? 0
        let successes = snapshot?["successes"] as? Int ?? 0
        let failures = max(0, attempts - successes)
        let height = snapshot?["height"] as? Int ?? 0
        let incomplete = snapshot?["incomplete"] as? Bool ?? false
        let last = snapshot?["last"] as? String
        let lastLabel = Self.healthReasonLabel(last: last, height: height, incomplete: incomplete)
        let rate = attempts > 0 ? Int((Double(successes) / Double(attempts) * 100).rounded()) : 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(module.name).font(.ui(14))
                if !module.enabled { Text("Off").font(.ui(12)).foregroundStyle(Color.text2) }
                Spacer()
                if attempts > 0 {
                    Text("\(successes)/\(attempts) passed (\(rate)%)").font(.ui(13)).foregroundStyle(Color.text2).monospacedDigit()
                }
                testButton(module)
            }
            if attempts > 0 {
                ProgressBar(value: Double(successes) / Double(attempts)).accessibilityHidden(true)
            }
            if let result = modules.results[module.id] { resultLine(result) }
            else {
                Text(failures > 0 && last == "ready" ? "\(lastLabel) · \(failures) recent failure\(failures == 1 ? "" : "s")" : lastLabel)
                    .font(.ui(12))
                    .foregroundStyle(last != nil && last != "ready" ? Color.orange : Color.text2)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }
}

/// Install one script from an HTTPS address.
struct AddModuleSheet: View {
    let modules: Modules
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var address = ""

    private var url: URL? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }

    var body: some View {
        SheetScaffold(title: "Add from URL") {
            GroupedSection(footer: "The source runs JavaScript from this address. Only add code you trust.") {
                GroupedRow(title: "Address") {
                    TextField("https://…/module.js", text: $address).textFieldStyle(.plain)
                        .multilineTextAlignment(.trailing).accessibilityLabel("Script address")
                }
                GroupedRow(title: "Name") {
                    TextField("Shown in your sources", text: $name).textFieldStyle(.plain)
                        .multilineTextAlignment(.trailing).accessibilityLabel("Name")
                }
            }
            if !address.isEmpty && url == nil {
                Text("Enter an address that starts with https://").font(.ui(12)).foregroundStyle(.orange).padding(.horizontal, 16)
            }
        } actions: {
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SecondaryButtonStyle())
            Button("Install") {
                guard let url else { return }
                dismiss()
                Task { await modules.installCustom(url: url, name: name) }
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            .disabled(url == nil || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .frame(width: 480)
    }
}

/// Extra catalogs: add, list and remove. Adult catalogs install their sources when added.
struct CatalogSheet: View {
    let modules: Modules
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var removing: URL?
    @State private var found: [ModuleCatalogEntry] = []
    @State private var working = false

    private var url: URL? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }

    var body: some View {
        SheetScaffold(title: "Extra catalogs") {
            if modules.adult {
                GroupedSection {
                    Button { run(ModuleLibraryClient.publicCatalog) } label: {
                        GroupedRow(title: "Add Saizen catalog", symbol: "shippingbox").contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                }
            }
            GroupedSection(footer: "Sources from added catalogs appear in Browse.") {
                GroupedRow(title: "Address") {
                    TextField("https://…/index.json", text: $address).textFieldStyle(.plain)
                        .multilineTextAlignment(.trailing).accessibilityLabel("Catalog address")
                        .onSubmit(add)
                }
            }
            if modules.extra.isEmpty {
                Text("No extra catalogs yet.").font(.ui(13)).foregroundStyle(Color.text2).padding(.horizontal, 16)
            } else {
                GroupedSection(header: "Added") {
                    ForEach(modules.extra, id: \.self) { url in
                        GroupedRow(title: url.host ?? url.absoluteString, detail: url.absoluteString) {
                            Button("Remove", systemImage: "minus.circle.fill") { removing = url }
                                .labelStyle(.iconOnly).buttonStyle(PressFeedback()).foregroundStyle(.red)
                                .accessibilityLabel("Remove \(url.host ?? "catalog")")
                        }
                    }
                }
            }
        } actions: {
            if working { ProgressView().controlSize(.small) }
            Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SecondaryButtonStyle())
            Button("Add catalog", action: add)
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(url == nil || working || modules.extra.contains { $0 == url })
        }
        .frame(width: 520)
        .disabled(working)
        .alert("Remove catalog?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
               presenting: removing) { url in
            Button("Remove", role: .destructive) { Task { await modules.removeCatalog(url) } }
            Button("Cancel", role: .cancel) {}
        } message: { url in Text("Its sources leave Browse. Installed sources stay.\n\(url.absoluteString)") }
        .alert("Install these sources?", isPresented: Binding(get: { !found.isEmpty }, set: { if !$0 { found = [] } }),
               presenting: found) { entries in
            Button("Install") { Task { working = true; await modules.install(entries); working = false } }
            Button("Not now", role: .cancel) {}
        } message: { entries in
            Text(entries.map { "\($0.sourceName)\n\($0.scriptUrl)" }.joined(separator: "\n\n"))
        }
    }

    private func add() {
        guard let url else { return }
        run(url)
    }

    private func run(_ url: URL) {
        working = true
        Task {
            let entries = await modules.addCatalog(url)
            working = false
            guard let entries else { return }
            address = ""
            let installed = Set(modules.installed.map(\.id))
            if modules.adult { found = entries.filter { !installed.contains($0.id) } }
        }
    }
}
