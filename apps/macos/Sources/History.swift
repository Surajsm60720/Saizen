import Foundation

struct Checkpoint: Codable, Identifiable {
    let anime: Anime
    let episode: Int
    let position: Double
    let duration: Double
    var id: Int { anime.id }
    var fraction: Double { duration > 0 ? min(1, position / duration) : 0 }
}

@MainActor
@Observable
final class History {
    private let defaults: UserDefaults?
    private let settings: UserDefaults
    var persistent: Bool { defaults != nil }
    private(set) var entries: [Checkpoint] = []
    private(set) var watched: [Int: Set<Int>] = [:]
    private(set) var connected: Bool
    private(set) var syncing = false
    private(set) var status = ""
    private var points: [Int: WatchPoint] = [:]
    private var syncTask: Task<Void, Never>?
    private var syncAgain = false
    private let exchange: @Sendable ([WatchPoint]) throws -> [WatchPoint]
    var onCompletion: ((Anime, Int) -> Void)?

    init(defaults: UserDefaults? = .standard, connected: Bool = WatchSync.connected,
         exchange: @escaping @Sendable ([WatchPoint]) throws -> [WatchPoint] = { try WatchSync.exchange($0) }) {
        self.defaults = defaults
        self.connected = connected
        self.exchange = exchange
        settings = defaults ?? .standard
        if let data = defaults?.data(forKey: "watchHistory") {
            entries = (try? JSONDecoder().decode([Checkpoint].self, from: data)) ?? []
        }
        if let data = defaults?.data(forKey: "watchedEpisodes") {
            watched = (try? JSONDecoder().decode([Int: Set<Int>].self, from: data)) ?? [:]
        }
        if let data = defaults?.data(forKey: "watchPoints") {
            points = (try? JSONDecoder().decode([Int: WatchPoint].self, from: data)) ?? [:]
        }
        for entry in entries where entry.id > 0 && points[entry.id] == nil {
            points[entry.id] = makePoint(entry, completed: false, timestamp: 1)
        }
    }

    func checkpoint(for anime: Anime) -> Checkpoint? {
        entries.first { $0.anime.matches(anime) }
    }

    func isHidden(_ anime: Anime) -> Bool {
        points[anime.id]?.deleted == true || points[anime.id]?.completed == true && checkpoint(for: anime) == nil
    }

    func record(_ value: Checkpoint, finished: Bool = false, replay: Bool = false) {
        guard value.duration.isFinite, value.duration > 0, value.position.isFinite, value.position >= 0 else { return }
        if !replay && points[value.id]?.episode == value.episode && points[value.id]?.completed == true { return }
        let threshold = settings.object(forKey: "watchedPercent") as? Double ?? 90
        let complete = finished || value.fraction * 100 >= threshold
        update(value, completed: complete)
    }

    func markWatched(_ anime: Anime, episode: Int) {
        guard anime.isEpisodeAired(episode) else { return }
        update(Checkpoint(anime: anime, episode: episode, position: 0, duration: 0), completed: true)
        sync()
    }

    func refreshAnime(_ fresh: Anime) {
        var changed = false
        for i in entries.indices where entries[i].anime.matches(fresh) {
            entries[i] = Checkpoint(anime: fresh, episode: entries[i].episode,
                                    position: entries[i].position, duration: entries[i].duration)
            changed = true
        }
        if changed { save() }
    }

    private func update(_ value: Checkpoint, completed: Bool) {
        let point = makePoint(value, completed: completed)
        if !value.anime.isRestricted && value.id > 0 { points[value.id] = point }
        apply(point, to: value.anime)
        save()
        if completed { onCompletion?(value.anime, value.episode) }
    }

    private func makePoint(_ value: Checkpoint, completed: Bool, timestamp: Int64 = WatchPoint.now,
                           deleted: Bool = false) -> WatchPoint {
        WatchPoint(anilistId: value.id, episode: value.episode, positionSec: min(value.position, value.duration),
                   durationSec: value.duration, completed: completed,
                   updatedAt: max(timestamp, (points[value.id]?.updatedAt ?? 0) + 1),
                   totalEpisodes: value.anime.episodes, idMal: value.anime.idMal, title: value.anime.name,
                   cover: value.anime.coverImage.large?.absoluteString, deleted: deleted)
    }

    private func apply(_ point: WatchPoint, to anime: Anime) {
        entries.removeAll { $0.anime.matches(anime) }
        guard point.deleted != true else { return }
        if point.completed {
            watched[anime.id, default: []].insert(point.episode)
            guard anime.hasNext(after: point.episode) else { return }
        }
        let entry = Checkpoint(anime: anime, episode: point.episode + (point.completed ? 1 : 0),
                               position: point.completed ? 0 : point.positionSec,
                               duration: point.completed ? 0 : point.durationSec)
        entries.insert(entry, at: 0)
        entries = Array(entries.prefix(24))
    }

    func clear() {
        entries = []
        points = [:]
        watched = [:]
    }

    func remove(_ id: Int) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        remove(entry)
    }

    func remove(_ entry: Checkpoint) {
        if persistent && !entry.anime.isRestricted {
            points[entry.id] = makePoint(entry, completed: false, deleted: true)
        }
        entries.removeAll { $0.anime.matches(entry.anime) }
        save()
        sync()
    }

    private func save() {
        guard let defaults else { return }
        defaults.set(try? JSONEncoder().encode(entries), forKey: "watchHistory")
        defaults.set(try? JSONEncoder().encode(watched), forKey: "watchedEpisodes")
        defaults.set(try? JSONEncoder().encode(points), forKey: "watchPoints")
    }

    func connect(_ folder: URL) {
        do {
            try WatchSync.connect(folder)
            connected = true
            sync()
        } catch {
            status = "Couldn’t open this folder."
        }
    }

    func pauseSync() {
        syncAgain = false
        syncTask?.cancel()
    }

    func disconnect() {
        pauseSync()
        WatchSync.disconnect()
        connected = false
        status = ""
    }

    func sync() {
        guard persistent && connected else { return }
        if syncing {
            syncAgain = true
            return
        }
        syncing = true
        status = "Syncing…"
        let local = points.values.filter { $0.anilistId > 0 }
        syncTask = Task {
            defer {
                syncing = false
                if syncAgain {
                    syncAgain = false
                    sync()
                }
            }
            do {
                let exchange = self.exchange
                let merged = try await Task.detached { try exchange(local) }.value
                guard !Task.isCancelled else { return }
                var missing = false
                for point in merged.sorted(by: { $0.updatedAt < $1.updatedAt }) {
                    guard !Task.isCancelled else { return }
                    guard point.updatedAt > (points[point.anilistId]?.updatedAt ?? 0) else { continue }
                    if point.deleted == true {
                        entries.removeAll { $0.id == point.anilistId }
                    } else {
                        let cached = entries.first { $0.id == point.anilistId }?.anime
                        var anime = cached
                        if anime == nil { anime = try? await Catalog.byID(point.anilistId) }
                        guard let anime, !anime.isRestricted else { missing = true; continue }
                        guard !Task.isCancelled, point.updatedAt > (points[point.anilistId]?.updatedAt ?? 0) else { continue }
                        apply(point, to: anime)
                    }
                    points[point.anilistId] = point
                }
                save()
                status = missing ? "Some titles couldn’t load. Try again." : "Synced at " + Date().formatted(date: .omitted, time: .shortened)
            } catch {
                guard !Task.isCancelled else { return }
                status = "Couldn’t sync. Check the shared folder."
            }
        }
    }
}
