import SwiftUI

struct Schedule: View {
    let library: Library
    @Environment(Appearance.self) private var appearance
    @State private var myList = false
    private let calendar = Calendar.current
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var now = Date()
    @State private var slots: [AiringSlot] = []
    @State private var loading = true
    @State private var failed = false
    @State private var reload = 0

    private var days: [Date] {
        let today = calendar.startOfDay(for: now)
        let offset = (calendar.component(.weekday, from: today) + 5) % 7
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - offset, to: today) }
    }

    private var visible: [AiringSlot] {
        var current = SearchFilters()
        current.useCurrentSeason(at: now)
        return slots.filter { slot in
            guard let anime = slot.media else { return false }
            if myList && !library.incognito && library.trackers.connected {
                let status = library.trackers.entry(anime)?.status
                return status == .current || status == .repeating
            }
            return anime.status == "RELEASING" && (anime.seasonYear == nil || anime.seasonYear == current.year)
                && (anime.season == nil || anime.season == current.season)
        }
    }

    var body: some View {
        let week = visible
        let isToday = calendar.isDate(day, inSameDayAs: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if let start = days.first, let end = days.last {
                        Text("\(start.formatted(.dateTime.month(.abbreviated).day())) – \(end.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.ui(28, .bold)).accessibilityAddTraits(.isHeader)
                    }
                    Spacer()
                    if library.trackers.connected && !library.incognito {
                        Picker("Schedule", selection: $myList) {
                            Text("My list").tag(true)
                            Text("Current season").tag(false)
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                    Button("Refresh", systemImage: "arrow.clockwise") { reload += 1 }
                        .labelStyle(.iconOnly).buttonStyle(RoundIconButtonStyle(size: 32)).disabled(loading)
                        .help("Refresh")
                    Button("Today") { day = calendar.startOfDay(for: now) }
                        .buttonStyle(PressFeedback())
                        .font(.ui(13, .medium))
                        .padding(.horizontal, 13).frame(height: 30)
                        .foregroundStyle(isToday ? Color.text2 : appearance.accent)
                        .background(Color.cell, in: Capsule())
                        .disabled(isToday)
                        .accessibilityHint("Shows today’s episodes")
                }
                FlowLayout(spacing: 8) {
                    ForEach(days, id: \.self) { date in
                        let count = week.filter { calendar.isDate($0.date, inSameDayAs: date) }.count
                        let label = date.formatted(.dateTime.weekday(.abbreviated)) + " " + date.formatted(.dateTime.day())
                        Chip(title: loading ? label : "\(label) · \(count)", selected: day == date) { day = date }
                            .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide).month(.wide).day())), \(count) episodes")
                    }
                }
                .padding(.top, 14)
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 80).accessibilityLabel("Loading schedule")
                } else if failed {
                    EmptyState(symbol: "wifi.exclamationmark", title: "Couldn’t load the schedule",
                               message: "Check your connection and try again.") {
                        Button("Retry") { reload += 1 }.buttonStyle(.bordered)
                    }
                } else {
                    let today = week.filter { calendar.isDate($0.date, inSameDayAs: day) }
                    let earlier = isToday ? today.filter { $0.date <= now } : []
                    let upcoming = isToday ? today.filter { $0.date > now } : today
                    if today.isEmpty {
                        EmptyState(symbol: "calendar", title: "No episodes",
                                   message: myList ? "Nothing from your list airs on this day." : "Nothing airs on this day.")
                    } else {
                        if !upcoming.isEmpty {
                            group(isToday ? "Coming up" : day.formatted(.dateTime.weekday(.wide)), slots: upcoming,
                                  next: isToday ? upcoming.first?.id : nil)
                        }
                        if !earlier.isEmpty { group("Earlier today", slots: earlier, next: nil) }
                    }
                }
            }
            .frame(maxWidth: Metrics.readable, alignment: .leading)
            .padding(.horizontal, Metrics.margin)
            .padding(.top, 96).padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .background(Color.cinema)
        .onAppear { myList = library.trackers.connected && !library.incognito }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { date in
            if !calendar.isDate(now, inSameDayAs: date) {
                day = calendar.startOfDay(for: date)
                reload += 1
            }
            now = date
        }
        .task(id: reload) {
            loading = true
            failed = false
            guard let start = days.first, let end = calendar.date(byAdding: .day, value: 7, to: start) else { return }
            do { slots = try await Catalog.schedule(from: start, to: end) }
            catch { failed = true }
            loading = false
        }
    }

    private func group(_ title: String, slots: [AiringSlot], next: Int?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: title, accessory: String(slots.count)).padding(.top, 28)
            LazyVStack(spacing: 0) {
                ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                    if let anime = slot.media {
                        let parts = [slot.date.formatted(.dateTime.hour().minute()), "Episode \(slot.episode)",
                                     anime.format.map(Anime.formatLabel), slot.id == next ? "Up next" : nil]
                        ListRow(title: anime.name, subtitle: parts.compactMap { $0 }.joined(separator: " · "),
                                separatorInset: 62, showsSeparator: index < slots.count - 1) {
                            library.detail = anime
                        } leading: {
                            Artwork(url: anime.coverImage.large).frame(width: 48, height: 68)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }
        }
    }
}
