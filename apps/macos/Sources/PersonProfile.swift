import SwiftUI

struct Biography {
    struct Part {
        let text: String
        let spoiler: Bool
    }
    struct Fact: Equatable {
        let label: String
        let value: String
        var spoiler = false
    }
    struct Link: Equatable {
        let title: String
        let url: URL
    }
    let parts: [Part]
    /// Labelled lines such as `__Height:__ 157 cm`, lifted out of the prose.
    let facts: [Fact]
    /// Outside links such as a social profile. AniList links stay inline as plain text.
    let links: [Link]

    init(_ raw: String?) {
        var facts: [Fact] = []
        var links: [Link] = []
        var lines: [String] = []
        let factPattern = try! Regex(#"^\s*(?:__|\*\*)([^_*:\n]{1,32}?)(?::\s*(?:__|\*\*)|(?:__|\*\*)\s*:)\s*(.+?)\s*$"#, as: (Substring, Substring, Substring).self)
        let linkPattern = try! Regex(#"\[([^\]]+)\]\(\s*(https?://[^)\s]+)\s*\)"#, as: (Substring, Substring, Substring).self)
        for line in Biography.markSpoilers(raw ?? "").components(separatedBy: "\n") {
            if let match = line.wholeMatch(of: factPattern) {
                let value = String(match.output.2)
                if value.count <= 120 {
                    let spoiler = value.contains(Biography.open)
                    let clean = Biography.inline(value.filter { $0 != Biography.open && $0 != Biography.close })
                    let label = String(match.output.1).trimmingCharacters(in: .whitespaces)
                    if !clean.isEmpty, !facts.contains(where: { $0.label.caseInsensitiveCompare(label) == .orderedSame }) {
                        facts.append(Fact(label: label, value: clean, spoiler: spoiler))
                    }
                    continue
                }
            }
            // A line made only of outside links, such as "[Twitter](…) | [Agency](…)", moves to Links.
            // Links inside a sentence stay inline as plain text.
            var rest = line
            var found: [Link] = []
            for match in line.matches(of: linkPattern) {
                guard let url = URL(string: String(match.output.2)), let host = url.host?.lowercased(),
                      host != "anilist.co", !host.hasSuffix(".anilist.co") else { continue }
                if url.scheme == "https" { found.append(Link(title: Biography.inline(String(match.output.1)), url: url)) }
                rest = rest.replacingOccurrences(of: String(match.output.0), with: "")
            }
            if rest != line && rest.trimmingCharacters(in: CharacterSet(charactersIn: " \t|,/·-–—")).isEmpty {
                for link in found where !links.contains(where: { $0.url == link.url }) { links.append(link) }
                continue
            }
            lines.append(line)
        }
        let text = Biography.inline(lines.joined(separator: "\n"))
            .replacingOccurrences(of: "(?m)^[ \\t]*[-*][ \\t]+", with: "• ", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        var remaining = text[...]
        var result: [Part] = []
        var spoiler = false
        while !remaining.isEmpty {
            let marker = remaining.firstIndex(of: spoiler ? Biography.close : Biography.open)
            let part = remaining[..<(marker ?? remaining.endIndex)].trimmingCharacters(in: .whitespacesAndNewlines)
            if !part.isEmpty {
                // Lines of one spoiler were marked separately. Show them together.
                if spoiler, let last = result.last, last.spoiler {
                    result[result.count - 1] = Part(text: last.text + "\n" + part, spoiler: true)
                } else {
                    result.append(Part(text: part, spoiler: spoiler))
                }
            }
            guard let marker else { break }
            remaining = remaining[remaining.index(after: marker)...]
            spoiler.toggle()
        }
        parts = result
        self.facts = facts
        self.links = links
    }

    private static let open: Character = "\u{1}"
    private static let close: Character = "\u{2}"

    /// Replaces AniList's `~!` and `!~` with private markers around every line of a spoiler,
    /// so reading one line at a time can't expose part of it.
    private static func markSpoilers(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n").filter { $0 != open && $0 != close }
        func hide(_ body: Substring) -> String {
            body.filter { $0 != open && $0 != close }.split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.allSatisfy(\.isWhitespace) ? "" : "\(open)\($0)\(close)" }.joined(separator: "\n")
        }
        let pair = try! Regex(#"~!((?:(?!~!)[\s\S])*?)!~"#, as: (Substring, Substring).self)
        text = text.replacing(pair) { hide($0.output.1) }
        // Hide the rest after an opening marker nobody closed. "Nya~!" is speech, not a marker.
        var search = text.startIndex
        while let marker = text.range(of: "~!", range: search..<text.endIndex) {
            let speech = marker.lowerBound > text.startIndex && (text[text.index(before: marker.lowerBound)].isLetter
                || text[text.index(before: marker.lowerBound)].isNumber)
            if !speech {
                text = text[..<marker.lowerBound] + hide(text[marker.upperBound...])
                break
            }
            search = marker.upperBound
        }
        return text
    }

    /// Strips HTML, entities, links and emphasis markers from AniList markdown.
    static func inline(_ text: String) -> String {
        text
            .replacingOccurrences(of: "<br\\s*/?>|</p>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>\u{1}\u{2}]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\\[([^\\]]+)\\]\\(https?://[^)]+\\)", with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "(__|\\*\\*)(.+?)\\1", with: "$2", options: .regularExpression)
            .replacingOccurrences(of: "(?<!\\w)(_|\\*)([^\\n*_]+?)\\1(?!\\w)", with: "$2", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}

/// A date where any part may be missing. Labels show only the parts that are known.
struct PartialDate: Decodable, Equatable {
    var year: Int?
    var month: Int?
    var day: Int?

    func label(locale: Locale = .current) -> String? {
        let validMonth = month.flatMap { (1...12).contains($0) ? $0 : nil }
        let validYear = year.flatMap { $0 > 0 ? $0 : nil }
        var validDay = day.flatMap { (1...31).contains($0) ? $0 : nil }
        guard validMonth != nil || validYear != nil else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = TimeZone(identifier: "UTC")!
        if let d = validDay, let m = validMonth {
            // Reject impossible days such as 31 February. A leap year keeps 29 February.
            let probe = DateComponents(year: validYear ?? 2000, month: m, day: d)
            if let date = calendar.date(from: probe), calendar.component(.day, from: date) != d { validDay = nil }
        }
        if validMonth == nil { validDay = nil }
        let template: String
        switch (validYear != nil, validMonth != nil, validDay != nil) {
        case (true, true, true): template = "yMMMd"
        case (false, true, true): template = "MMMd"
        case (true, true, false): template = "yMMMM"
        case (false, true, false): template = "MMMM"
        default: template = "y"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        let components = DateComponents(year: validYear ?? 2000, month: validMonth ?? 1, day: validDay ?? 1)
        return calendar.date(from: components).map(formatter.string(from:))
    }
}

struct PersonProfile: View {
    struct Key: Hashable {
        let id: Int
        let character: Bool
        init(_ person: Person) { id = person.id; character = person.character }
    }

    struct Profile: Decodable {
        struct PageInfo: Decodable { let hasNextPage: Bool? }
        struct Connection<T: Decodable>: Decodable {
            var edges: [T]
            var pageInfo: PageInfo?
        }
        struct Credit: Decodable {
            let node: Anime?
            let characterRole: String?
            let staffRole: String?
            let voiceActors: [Person]?
        }
        struct CreditCard: Identifiable {
            let anime: Anime
            var roles: [String] = []
            var id: Int { anime.id }
            var kind: String? {
                switch anime.format {
                case "MANGA": "Manga"
                case "NOVEL": "Light novel"
                case "ONE_SHOT": "One shot"
                default: nil
                }
            }
            var subtitle: String { ([kind].compactMap { $0 } + roles).joined(separator: " · ") }
        }
        struct Names: Decodable { let alternative: [String]? }
        /// AniList returns a character's age as text and a staff member's as a number.
        struct Age: Decodable {
            let text: String
            init(from decoder: Decoder) throws {
                let value = try decoder.singleValueContainer()
                if let number = try? value.decode(Int.self) { text = String(number) }
                else { text = try value.decode(String.self) }
            }
        }

        let name: Names?
        let description: String?
        let siteUrl: URL?
        let favourites: Int?
        let age: Age?
        let gender: String?
        let bloodType: String?
        let homeTown: String?
        let yearsActive: [Int]?
        let primaryOccupations: [String]?
        let dateOfBirth: PartialDate?
        let dateOfDeath: PartialDate?
        var media: Connection<Credit>?
        var staffMedia: Connection<Credit>?
        var characters: Connection<TitleInfo.Role>?

        var creditRows: [Credit] { (media ?? staffMedia)?.edges ?? [] }
        var moreCredits: Bool { (media ?? staffMedia)?.pageInfo?.hasNextPage == true }
        var hasMore: Bool {
            (media ?? staffMedia)?.pageInfo?.hasNextPage == true || characters?.pageInfo?.hasNextPage == true
        }

        var credits: [CreditCard] {
            var cards: [CreditCard] = []
            for row in creditRows {
                guard let anime = row.node, !anime.isRestricted else { continue }
                if !cards.contains(where: { $0.id == anime.id }) { cards.append(CreditCard(anime: anime)) }
                guard let index = cards.firstIndex(where: { $0.id == anime.id }),
                      let role = Profile.roleLabel(row.staffRole ?? row.characterRole),
                      !cards[index].roles.contains(role) else { continue }
                cards[index].roles.append(role)
            }
            return cards
        }

        /// Japanese voice actors across this character's appearances, most frequent first.
        var voiceActors: [Person] {
            var counts: [Int: (Person, Int)] = [:]
            var order: [Int] = []
            for row in media?.edges ?? [] {
                for actor in row.voiceActors ?? [] {
                    if counts[actor.id] == nil { order.append(actor.id); counts[actor.id] = (actor, 0) }
                    counts[actor.id]?.1 += 1
                }
            }
            return order.compactMap { counts[$0] }.sorted { $0.1 > $1.1 }.map(\.0)
        }

        /// Facts with labels, built only from the fields AniList returned.
        func facts(character: Bool, biography: Biography) -> [Biography.Fact] {
            var rows: [Biography.Fact] = []
            func add(_ label: String, _ value: String?) {
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
                rows.append(Biography.Fact(label: label, value: value))
            }
            if !character {
                add("Occupation", primaryOccupations?.filter { !$0.isEmpty }.joined(separator: ", "))
            }
            add("Gender", gender)
            add("Age", age?.text)
            add("Birthday", dateOfBirth?.label())
            if !character {
                add("Died", dateOfDeath?.label())
                add("Years active", Profile.yearsActive(yearsActive ?? [], ended: dateOfDeath?.year))
                add("Hometown", homeTown)
            }
            add("Blood type", bloodType)
            if character, let names = name?.alternative?.filter({ !$0.isEmpty }), !names.isEmpty {
                add("Also known as", names.prefix(3).joined(separator: ", "))
            }
            for fact in biography.facts where !rows.contains(where: { $0.label.caseInsensitiveCompare(fact.label) == .orderedSame }) {
                rows.append(fact)
            }
            if let favourites, favourites > 0 { add("Favourites", favourites.formatted()) }
            return rows
        }

        static func yearsActive(_ years: [Int], ended: Int? = nil) -> String? {
            let years = years.filter { $0 > 0 }
            guard let start = years.first else { return nil }
            if years.count > 1, let end = years.last, end != start { return "\(start)–\(end)" }
            if let ended, ended >= start { return ended == start ? String(start) : "\(start)–\(ended)" }
            return "\(start)–present"
        }

        static func roleLabel(_ raw: String?) -> String? {
            guard let raw, !raw.isEmpty else { return nil }
            return raw == raw.uppercased() ? raw.capitalized : raw
        }

        static func load(_ person: Person, page: Int = 1) async throws -> Profile {
            struct Response: Decodable { let Character: Profile?; let Staff: Profile? }
            let kind = person.character ? "Character" : "Staff"
            let pageInfo = "pageInfo { hasNextPage }"
            let credits = person.character
                ? "media(page:$page,perPage:25,sort:[POPULARITY_DESC]) { \(pageInfo) edges { characterRole voiceActors(language:JAPANESE,sort:[RELEVANCE,ID]) { id name { full native } image { large } } node { \(Catalog.fields) isAdult } } }"
                : "staffMedia(page:$page,perPage:25,sort:[START_DATE_DESC]) { \(pageInfo) edges { staffRole node { \(Catalog.fields) isAdult } } }"
            let extra = person.character
                ? "name { alternative }"
                : "homeTown yearsActive primaryOccupations dateOfDeath { year month day } characters(page:$page,perPage:25,sort:[FAVOURITES_DESC]) { \(pageInfo) edges { role node { id name { full native } image { large } } } }"
            let query = """
            query($id:Int,$page:Int) { \(kind)(id:$id) {
              description(asHtml:false) siteUrl favourites gender age bloodType dateOfBirth { year month day } \(extra)
              \(credits)
            } }
            """
            let result: Response = try await Catalog.request(query: query, variables: ["id": person.id, "page": page])
            guard let profile = result.Character ?? result.Staff else { throw URLError(.badServerResponse) }
            return profile
        }

        /// Appends a later page of credits and voice roles.
        mutating func append(_ next: Profile) {
            if let more = next.media { media?.edges += more.edges; media?.pageInfo = more.pageInfo }
            if let more = next.staffMedia { staffMedia?.edges += more.edges; staffMedia?.pageInfo = more.pageInfo }
            if let more = next.characters { characters?.edges += more.edges; characters?.pageInfo = more.pageInfo }
        }
    }

    let library: Library
    let person: Person
    @Environment(Appearance.self) private var appearance
    @State private var loaded: (key: Key, profile: Profile)?
    @State private var biography = Biography(nil)
    @State private var failed = false
    @State private var reload = 0
    @State private var expanded = false
    @State private var page = 1
    @State private var loadingMore = false
    @State private var moreFailed = false
    @State private var revealed: Set<String> = []

    private var key: Key { Key(person) }
    /// The loaded profile, only while it still belongs to the person on screen.
    private var profile: Profile? { loaded?.key == key ? loaded?.profile : nil }

    private var kindLabel: String {
        person.character ? "Character" : person.voiceActor ? "Voice actor" : "Staff"
    }

    private var roleLine: String? {
        guard !person.role.isEmpty else { return nil }
        if person.voiceActor { return "Voice of \(person.role)" }
        if person.character, ["Main", "Supporting", "Background"].contains(person.role) { return "\(person.role) character" }
        return person.role
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 980
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(compact: proxy.size.width < 980).padding(.bottom, 8)
                    content(wide: wide)
                        .frame(maxWidth: Metrics.readable, alignment: .leading)
                        .padding(.horizontal, Metrics.margin)
                        .frame(maxWidth: .infinity)
                }
                .padding(.bottom, 44)
            }
            .scrollIndicators(.automatic)
        }
        .background {
            ZStack(alignment: .top) {
                Color.cinema
                Artwork(url: person.image?.large)
                    .frame(height: 460).blur(radius: 60).opacity(0.32)
                    .mask(LinearGradient(colors: [.black, .black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
            }.ignoresSafeArea()
        }
        .task(id: [key.id, key.character ? 1 : 0, reload]) {
            let requested = key
            failed = false
            page = 1
            moreFailed = false
            if loaded?.key != requested { loaded = nil; biography = Biography(nil); expanded = false; revealed = [] }
            do {
                let result = try await Profile.load(person)
                guard !Task.isCancelled, requested == key else { return }
                biography = Biography(result.description)
                loaded = (requested, result)
            } catch { if !Task.isCancelled && requested == key { failed = true } }
        }
    }

    private func header(compact: Bool) -> some View {
        VStack(spacing: 10) {
            Artwork(url: person.image?.large)
                .frame(width: compact ? 116 : 150, height: compact ? 164 : 212)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(0.08)) }
                .shadow(color: .black.opacity(0.45), radius: 22, y: 12)
                .padding(.bottom, 8)
            Label(kindLabel, systemImage: person.voiceActor ? "mic.fill" : person.character ? "person.fill" : "person.text.rectangle")
                .font(.ui(13, .medium)).foregroundStyle(Color.text2)
            Text(person.name.full)
                .font(.heading(compact ? 30 : 36)).multilineTextAlignment(.center)
                .lineLimit(3).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: .black.opacity(0.5), radius: 10)
                .textSelection(.enabled)
            if let native = person.name.native, native != person.name.full {
                Text(native).font(.ui(16)).foregroundStyle(Color.text2).textSelection(.enabled)
            }
            if let roleLine {
                Text(roleLine).font(.ui(15, .medium)).multilineTextAlignment(.center)
            }
            if let url = profile?.siteUrl, url.scheme == "https", url.host == "anilist.co" {
                Link(destination: url) {
                    Label("Open in AniList", systemImage: "arrow.up.right").font(.ui(13, .medium))
                        .padding(.horizontal, 14).frame(height: 30)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                .buttonStyle(PressFeedback())
                .padding(.top, 4)
                .help(url.absoluteString)
            }
        }
        .frame(maxWidth: 720)
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 92)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func content(wide: Bool) -> some View {
        let actors = person.voices.isEmpty ? Array((profile?.voiceActors ?? []).prefix(3)) : person.voices
        VStack(alignment: .leading, spacing: 0) {
            if !actors.isEmpty {
                SectionHeader(title: actors.count == 1 ? "Voice actor" : "Voice actors").padding(.top, 28).padding(.bottom, 10)
                VStack(spacing: 0) {
                    ForEach(Array(actors.enumerated()), id: \.element.id) { index, actor in
                        ListRow(title: actor.name.full, subtitle: ["Japanese", actor.name.native].compactMap { $0 }.joined(separator: " · "),
                                separatorInset: 58, showsSeparator: index < actors.count - 1) {
                            var voice = actor
                            voice.voiceActor = true
                            voice.role = person.name.full
                            library.openPerson(voice)
                        } leading: {
                            Artwork(url: actor.image?.large).frame(width: 44, height: 44).clipShape(Circle())
                        }
                        .accessibilityLabel("Voice actor, \(actor.name.full)")
                    }
                }
            }
            if let profile {
                let facts = profile.facts(character: person.character, biography: biography)
                if wide && !biography.parts.isEmpty && !facts.isEmpty {
                    HStack(alignment: .top, spacing: 36) {
                        about.frame(maxWidth: .infinity, alignment: .leading)
                        factList(facts).frame(width: 320)
                    }
                } else {
                    if !facts.isEmpty { factList(facts) }
                    if !biography.parts.isEmpty { about }
                }
                if !biography.links.isEmpty { links }
                if let roles = profile.characters?.edges, !roles.isEmpty {
                    voiceRoles(roles, more: profile.characters?.pageInfo?.hasNextPage == true)
                }
                credits(profile)
                if profile.hasMore {
                    HStack(spacing: 12) {
                        Button(loadingMore ? "Loading…" : moreFailed ? "Try again" : "Load more") { loadMore() }
                            .buttonStyle(.bordered).controlSize(.large).disabled(loadingMore)
                        if moreFailed { Text("Couldn’t load more.").font(.ui(13)).foregroundStyle(Color.text2) }
                    }
                    .frame(maxWidth: .infinity).padding(.top, 24)
                }
            } else if failed {
                EmptyState(symbol: "wifi.exclamationmark", title: "Couldn’t load this profile",
                           message: "Check your connection and try again.") {
                    Button("Retry") { reload += 1 }.buttonStyle(.bordered)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.top, 40)
                    .accessibilityLabel("Loading profile")
            }
        }
    }

    private func factList(_ facts: [Biography.Fact]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Details").padding(.top, 28).padding(.bottom, 10)
            GroupedSection {
                ForEach(facts, id: \.label) { fact in
                    if fact.spoiler && !revealed.contains(fact.label) {
                        Button { revealed.insert(fact.label) } label: {
                            HStack {
                                Text(fact.label).foregroundStyle(Color.text2)
                                Spacer()
                                Label("Show spoiler", systemImage: "eye").font(.ui(13))
                            }
                            .font(.ui(14)).padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(PressFeedback())
                        .accessibilityLabel("\(fact.label), spoiler. Show")
                    } else {
                        FactRow(label: fact.label, value: fact.value)
                    }
                }
            }
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "About").padding(.top, 28)
            ForEach(biography.parts.indices, id: \.self) { index in
                let part = biography.parts[index]
                if part.spoiler {
                    DisclosureGroup {
                        Text(part.text).padding(.top, 8).fixedSize(horizontal: false, vertical: true)
                    } label: {
                        Label("Spoiler", systemImage: "eye.slash").foregroundStyle(Color.text2)
                    }
                } else {
                    Text(part.text).lineLimit(expanded ? nil : 7)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if biography.parts.contains(where: { !$0.spoiler && ($0.text.count > 420 || $0.text.split(separator: "\n").count > 6) }) {
                Button(expanded ? "Show less" : "Read more") { expanded.toggle() }
                    .buttonStyle(PressFeedback()).font(.ui(14, .medium)).foregroundStyle(appearance.accent)
            }
        }
        .font(.ui(15)).lineSpacing(4).textSelection(.enabled)
        .frame(maxWidth: 680, alignment: .leading)
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Links").padding(.top, 28)
            FlowLayout(spacing: 8) {
                ForEach(biography.links, id: \.url) { link in
                    Link(destination: link.url) {
                        Label(link.title, systemImage: "arrow.up.right").font(.ui(13, .medium))
                            .padding(.horizontal, 13).frame(height: 30)
                            .background(Color.cell, in: Capsule())
                    }
                    .buttonStyle(PressFeedback())
                    .help(link.url.absoluteString)
                }
            }
        }
    }

    private func voiceRoles(_ roles: [TitleInfo.Role], more: Bool) -> some View {
        var seen: Set<Int> = []
        let items = roles.compactMap { row -> Person? in
            guard seen.insert(row.node.id).inserted else { return nil }
            var character = row.node
            character.character = true
            character.role = row.role.capitalized
            return character
        }
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Voice roles", accessory: countLabel(items.count, more: more)).padding(.top, 28)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(items) { item in
                        PersonCard(person: item) { library.openPerson(item) }
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private func credits(_ profile: Profile) -> some View {
        let titles = profile.credits
        if !titles.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: person.character ? "Appears in" : "Credits",
                              accessory: countLabel(titles.count, more: profile.moreCredits)).padding(.top, 28)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 170), spacing: 16, alignment: .top)], spacing: 22) {
                    ForEach(titles) { card in
                        Poster(anime: card.anime, subtitle: card.subtitle) { library.open(card.anime) }
                    }
                }
            }
        }
    }

    /// AniList's totals are estimates, so this counts what is on screen.
    private func countLabel(_ shown: Int, more: Bool) -> String {
        more ? "\(shown)+" : "\(shown)"
    }

    private func loadMore() {
        guard !loadingMore, profile != nil else { return }
        let requested = key
        let next = page + 1
        loadingMore = true
        moreFailed = false
        Task {
            defer { if requested == key { loadingMore = false } }
            do {
                let more = try await Profile.load(person, page: next)
                guard requested == key, var current = loaded, current.key == requested else { return }
                current.profile.append(more)
                loaded = current
                page = next
            } catch { if requested == key { moreFailed = true } }
        }
    }
}

struct PersonCard: View {
    let person: Person
    let action: () -> Void
    @Environment(Appearance.self) private var appearance
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Artwork(url: person.image?.large)
                    .frame(width: 92, height: 92)
                    .clipShape(Circle())
                    .overlay { Circle().stroke(hovering ? appearance.accent : .white.opacity(0.08), lineWidth: hovering ? 2 : 1) }
                Text(person.name.full).font(.ui(13, .medium)).lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                if !person.role.isEmpty {
                    Text(person.role).font(.ui(12)).foregroundStyle(Color.text2).lineLimit(1)
                }
            }
            .frame(width: 104)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .onHover { hovering = $0 }
        .help(person.role.isEmpty ? person.name.full : "\(person.name.full) · \(person.role)")
        .accessibilityLabel(person.role.isEmpty ? person.name.full : "\(person.name.full), \(person.role)")
    }
}

/// Wraps children onto new lines, for chips and links.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width && !current.items.isEmpty {
                rows.append(current)
                current = ([index], size.width, size.height)
            } else {
                current = (current.items + [index], needed, max(current.height, size.height))
            }
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}
