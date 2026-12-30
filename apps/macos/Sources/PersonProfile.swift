import SwiftUI

struct Biography {
    struct Part {
        let text: String
        let spoiler: Bool
    }
    let parts: [Part]

    init(_ raw: String?) {
        let text = (raw ?? "")
            .replacingOccurrences(of: "<br\\s*/?>|</p>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\\[([^\\]]+)\\]\\(https?://[^)]+\\)", with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "(__|\\*\\*)(.+?)\\1", with: "$2", options: .regularExpression)
            .replacingOccurrences(of: "(?<!\\w)(_|\\*)([^\\n]+?)\\1(?!\\w)", with: "$2", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        var remaining = text[...]
        var result: [Part] = []
        var spoiler = false
        while !remaining.isEmpty {
            let marker = remaining.range(of: spoiler ? "!~" : "~!")
            let part = remaining[..<(marker?.lowerBound ?? remaining.endIndex)].trimmingCharacters(in: .whitespacesAndNewlines)
            if !part.isEmpty { result.append(Part(text: part, spoiler: spoiler)) }
            guard let marker else { break }
            remaining = remaining[marker.upperBound...]
            spoiler.toggle()
        }
        parts = result
    }
}

struct PersonProfile: View {
    struct Profile: Decodable {
        struct Credit: Decodable {
            let node: Anime?
            let characterRole: String?
            let staffRole: String?
        }
        struct CreditCard: Identifiable {
            let anime: Anime
            var roles: [String] = []
            var id: Int { anime.id }
        }
        struct Birthday: Decodable {
            let year: Int?
            let month: Int?
            let day: Int?
            var label: String? {
                guard let month, (1...12).contains(month), let day, (1...31).contains(day) else { return nil }
                let date = "\(Calendar.current.shortMonthSymbols[month - 1]) \(day)"
                return year.map { "\(date), \($0)" } ?? date
            }
        }
        let description: String?
        let siteUrl: URL?
        let favourites: Int?
        let age: String?
        let gender: String?
        let homeTown: String?
        let dateOfBirth: Birthday?
        let media: TitleInfo.Edges<Credit>?
        let staffMedia: TitleInfo.Edges<Credit>?
        let characters: TitleInfo.Edges<TitleInfo.Role>?
        var credits: [CreditCard] {
            var cards: [CreditCard] = []
            for row in (media ?? staffMedia)?.edges ?? [] {
                guard let anime = row.node, !anime.isRestricted else { continue }
                if !cards.contains(where: { $0.id == anime.id }) { cards.append(CreditCard(anime: anime)) }
                guard let index = cards.firstIndex(where: { $0.id == anime.id }),
                      let role = row.staffRole ?? row.characterRole?.capitalized,
                      !cards[index].roles.contains(role) else { continue }
                cards[index].roles.append(role)
            }
            return cards
        }
        var facts: [String] {
            [gender, age.map { "Age \($0)" }, dateOfBirth?.label.map { "Born \($0)" }, homeTown,
             favourites.map { "\($0.formatted()) favourites" }].compactMap { $0 }.filter { !$0.isEmpty }
        }

        static func load(_ person: Person) async throws -> Profile {
            struct Response: Decodable { let Character: Profile?; let Staff: Profile? }
            let kind = person.character ? "Character" : "Staff"
            let credits = person.character ? "media" : "staffMedia"
            let role = person.character ? "characterRole" : "staffRole"
            let extra = person.character ? "age" : "homeTown characters(perPage:25){ edges { role node { id name { full native } image { large } } } }"
            let query = """
            query($id:Int) { \(kind)(id:$id) {
              description(asHtml:false) siteUrl favourites gender dateOfBirth { year month day } \(extra)
              \(credits)(type:ANIME,perPage:25) { edges { \(role) node { \(Catalog.fields) isAdult } } }
            } }
            """
            let result: Response = try await Catalog.request(query: query, variables: ["id": person.id])
            guard let profile = result.Character ?? result.Staff else { throw URLError(.badServerResponse) }
            return profile
        }
    }

    let library: Library
    let person: Person
    @Environment(Appearance.self) private var appearance
    @State private var profile: Profile?
    @State private var biography = Biography(nil)
    @State private var failed = false
    @State private var reload = 0
    @State private var expanded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header
                if !person.voices.isEmpty {
                    ForEach(person.voices) { actor in
                        Button { library.openPerson(actor) } label: {
                            HStack(spacing: 14) {
                                Artwork(url: actor.image?.large).frame(width: 44, height: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Japanese voice actor").foregroundStyle(.secondary).font(.bodyText(14))
                                    Text(actor.name.full).font(.bodyText(18).bold())
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(appearance.accent)
                            }.padding(12).contentShape(Rectangle())
                        }
                        .buttonStyle(PressFeedback())
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                if let profile {
                    if !biography.parts.isEmpty { about }
                    if let roles = profile.characters?.edges, !roles.isEmpty {
                        people("Voice roles", items: roles.map { row in
                            var character = row.node
                            character.character = true
                            character.role = row.role.capitalized
                            return character
                        })
                    }
                    credits(profile)
                } else if failed {
                    Failure(message: "Couldn’t load this profile.") { reload += 1 }
                } else {
                    ProgressView("Loading profile…").frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: 940, alignment: .leading)
            .padding(.horizontal, 36).padding(.top, 108).padding(.bottom, 44)
            .frame(maxWidth: .infinity)
        }
        .background {
            ZStack(alignment: .top) {
                Color.cinema
                Artwork(url: person.image?.large)
                    .frame(height: 440).blur(radius: 48).opacity(0.28)
                    .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
            }.ignoresSafeArea()
        }
        .task(id: reload) {
            failed = false
            do {
                let result = try await Profile.load(person)
                guard !Task.isCancelled else { return }
                biography = Biography(result.description)
                profile = result
            } catch { if !Task.isCancelled { failed = true } }
        }
    }

    private var header: some View {
        HStack(spacing: 26) {
            Artwork(url: person.image?.large)
                .frame(width: 154, height: 218)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
            VStack(alignment: .leading, spacing: 9) {
                Label(person.character ? "Character" : person.voiceActor ? "Voice actor" : "Staff",
                      systemImage: person.voiceActor ? "mic.fill" : "person.fill")
                    .foregroundStyle(appearance.accent).font(.bodyText(15).bold())
                Text(person.name.full).font(.heading(32)).fixedSize(horizontal: false, vertical: true)
                if let native = person.name.native, native != person.name.full {
                    Text(native).font(.title3).foregroundStyle(.secondary)
                }
                if !person.role.isEmpty {
                    Text(person.voiceActor ? "Voice of \(person.role)" : person.role).font(.bodyText(18).bold())
                }
                if let profile {
                    Text(profile.facts.joined(separator: "  ·  ")).foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                    if let url = profile.siteUrl, url.scheme == "https", url.host == "anilist.co" {
                        Link(destination: url) { Label("Open in AniList", systemImage: "arrow.up.right") }
                            .buttonStyle(PressFeedback()).foregroundStyle(appearance.accent)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("About").font(.heading(21))
            ForEach(biography.parts.indices, id: \.self) { index in
                let part = biography.parts[index]
                if part.spoiler {
                    DisclosureGroup("Story spoilers") { Text(part.text).padding(.top, 8) }
                } else {
                    Text(part.text).lineLimit(expanded ? nil : 6)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if biography.parts.contains(where: { !$0.spoiler && $0.text.count > 360 }) {
                Button(expanded ? "Show less" : "Read more") { expanded.toggle() }
                    .buttonStyle(PressFeedback()).foregroundStyle(appearance.accent)
            }
        }
        .font(.bodyText(17)).lineSpacing(5).textSelection(.enabled)
            .frame(maxWidth: 740, alignment: .leading)
    }

    private func people(_ title: String, items: [Person]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.heading(21))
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
            Text(person.character ? "Appears in" : "Credits").font(.heading(21))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 18, alignment: .top)], spacing: 23) {
                ForEach(titles) { card in
                    VStack(alignment: .leading, spacing: 5) {
                        Poster(anime: card.anime) { library.open(card.anime) }
                        if !card.roles.isEmpty {
                            Text(card.roles.joined(separator: " · ")).font(.bodyText(14)).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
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
            VStack(alignment: .leading, spacing: 7) {
                Artwork(url: person.image?.large)
                    .frame(width: 124, height: 166)
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                    .overlay {
                        RoundedRectangle(cornerRadius: 15).stroke(hovering ? appearance.accent : .white.opacity(0.1), lineWidth: 1.5)
                    }
                Text(person.name.full).font(.bodyText(16).bold()).lineLimit(2, reservesSpace: true)
                Text(person.role).font(.bodyText(14)).foregroundStyle(.secondary).lineLimit(2)
            }.frame(width: 124, alignment: .leading)
        }
        .buttonStyle(PressFeedback())
        .onHover { hovering = $0 }
        .help(person.name.full)
    }
}
