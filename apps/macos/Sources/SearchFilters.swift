import SwiftUI

struct SearchFilters: Equatable, Codable {
    var genres: Set<String> = []
    var year: Int?
    var season: String?
    var format: String?
    var status: String?
    var sort = "SEARCH_MATCH"
    var membership = "Any"

    static let genres = ["Action", "Adventure", "Comedy", "Drama", "Ecchi", "Fantasy", "Horror", "Mahou Shoujo",
                         "Mecha", "Music", "Mystery", "Psychological", "Romance", "Sci-Fi", "Slice of Life",
                         "Sports", "Supernatural", "Thriller"]
    static let sorts = [("SEARCH_MATCH", "Best match"), ("TRENDING_DESC", "Trending"), ("POPULARITY_DESC", "Popularity"),
                        ("SCORE_DESC", "Score"), ("START_DATE_DESC", "Newest release"), ("START_DATE", "Oldest release"),
                        ("TITLE_ROMAJI", "Title (romaji)"), ("TITLE_ENGLISH", "Title (English)")]
    mutating func useCurrentSeason(at now: Date = Date()) {
        let date = Calendar.current.dateComponents([.year, .month], from: now)
        year = date.year
        season = ["WINTER", "SPRING", "SUMMER", "FALL"][((date.month ?? 1) - 1) / 3]
    }

    var active: Bool { self != SearchFilters() }
}

struct FilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: SearchFilters
    let signedIn: Bool
    let apply: (SearchFilters) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Filters").font(.heading(24))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                ForEach(SearchFilters.genres, id: \.self) { genre in
                    Button(genre) {
                        if draft.genres.contains(genre) { draft.genres.remove(genre) }
                        else { draft.genres.insert(genre) }
                    }
                    .buttonStyle(PressFeedback())
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .foregroundStyle(draft.genres.contains(genre) ? Color.gold : .white)
                    .background(draft.genres.contains(genre) ? Color.gold.opacity(0.18) : .white.opacity(0.07), in: Capsule())
                }
            }
            Form {
                Picker("Year", selection: $draft.year) {
                    Text("Any").tag(nil as Int?)
                    ForEach((1900...Calendar.current.component(.year, from: Date()) + 1).reversed(), id: \.self) {
                        Text(String($0)).tag(Optional($0))
                    }
                }
                options("Season", selection: $draft.season, values: ["WINTER", "SPRING", "SUMMER", "FALL"])
                options("Format", selection: $draft.format, values: ["TV", "TV_SHORT", "MOVIE", "SPECIAL", "OVA", "ONA", "MUSIC"])
                options("Status", selection: $draft.status, values: ["FINISHED", "RELEASING", "NOT_YET_RELEASED", "CANCELLED", "HIATUS"])
                Picker("Sort", selection: $draft.sort) {
                    ForEach(SearchFilters.sorts, id: \.0) { Text($0.1).tag($0.0) }
                }
                if signedIn {
                    Picker("My list", selection: $draft.membership) {
                        ForEach(["Any", "In my list", "Not in my list"], id: \.self) { Text($0) }
                    }
                }
            }
            HStack {
                Button("Clear all") { draft = SearchFilters() }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply") { apply(draft); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 554)
    }

    private func options(_ label: String, selection: Binding<String?>, values: [String]) -> some View {
        Picker(label, selection: selection) {
            Text("Any").tag(nil as String?)
            ForEach(values, id: \.self) { value in
                Text(value.replacingOccurrences(of: "_", with: " ").capitalized).tag(Optional(value))
            }
        }
    }
}
