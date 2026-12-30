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
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                if let start = days.first, let end = days.last {
                    Text("\(start.formatted(.dateTime.month(.abbreviated).day())) – \(end.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.heading(22))
                }
                Spacer()
                if library.trackers.connected && !library.incognito {
                    Picker("Schedule", selection: $myList) {
                        Text("My list").tag(true)
                        Text("Current season").tag(false)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 240)
                }
                Button("Refresh", systemImage: "arrow.clockwise") { reload += 1 }
                    .labelStyle(.iconOnly).disabled(loading)
            }
            let week = visible
            HStack(spacing: 10) {
                ForEach(days, id: \.self) { date in
                    Button { day = date } label: {
                        VStack(spacing: 6) {
                            Text(date, format: .dateTime.weekday(.abbreviated))
                            Text(date, format: .dateTime.day()).font(.heading(20))
                            Text("\(week.filter { calendar.isDate($0.date, inSameDayAs: date) }.count) episodes")
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(day == date ? appearance.accent : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(day == date ? appearance.foreground : .white)
                    }
                    .buttonStyle(PressFeedback())
                }
            }
            if loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if failed {
                Failure(message: "Couldn’t load the schedule.") { reload += 1 }
            } else {
                let today = week.filter { calendar.isDate($0.date, inSameDayAs: day) }
                let isToday = calendar.isDate(day, inSameDayAs: now)
                let next = isToday ? today.first { $0.date > now }?.id : nil
                let earlier = isToday ? today.first { $0.date <= now }?.id : nil
                if today.isEmpty {
                    Text("No episodes scheduled.").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            ForEach(today) { slot in
                                if let anime = slot.media {
                                    if earlier == slot.id || next == slot.id {
                                        Text(earlier == slot.id ? "Earlier today" : "Coming up")
                                            .font(.heading(17)).frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    Button { library.detail = anime } label: {
                                        HStack(spacing: 18) {
                                            Text(slot.date, format: .dateTime.hour().minute()).frame(width: 90)
                                            Artwork(url: anime.coverImage.large).frame(width: 54, height: 78)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                            VStack(alignment: .leading, spacing: 6) {
                                                Text(anime.name).font(.bodyText(18).bold())
                                                HStack {
                                                    if slot.id == next { Text("Up next").foregroundStyle(appearance.accent) }
                                                    Text("Episode \(slot.episode)").foregroundStyle(.secondary)
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(PressFeedback())
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 104)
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
}
