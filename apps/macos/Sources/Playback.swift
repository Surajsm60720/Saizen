import AVKit
import SwiftUI

@MainActor
@Observable
final class Playback {
    let anime: Anime
    let episode: Int
    let player = AVPlayer()
    private let defaults = UserDefaults.standard
    var speed: Float = 1 {
        didSet {
            player.defaultRate = speed
            if player.rate != 0 { player.rate = speed }
        }
    }
    var fill = false
    let history: History
    private(set) var candidates: [StreamCandidate] = []
    private(set) var current: StreamCandidate?
    private(set) var error: String?
    private(set) var ended = false
    private(set) var subtitle = ""
    private(set) var tracks: [SidecarSubtitle] = []
    private(set) var selectedTrack: SidecarSubtitle?
    private(set) var subtitleFailed = false
    private var cues: [(start: Double, end: Double, text: String)] = []
    private var resolution: Task<Void, Never>?
    private var captions: Task<Void, Never>?
    private var status: NSKeyValueObservation?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var stallObserver: NSObjectProtocol?
    private var stallTask: Task<Void, Never>?
    private var stallTaskToken = UUID()
    private var stallAttempts = 0
    private var startupTask: Task<Void, Never>?
    private var startupTaskToken = UUID()
    private var userPaused = false
    var stallCheckInterval: Duration = .seconds(5)
    var maxStalledChecks: Int = 3
    var startupTimeout: Duration = .seconds(15)
    private var failed: [StreamCandidate] = []
    private var pendingResume: Double
    private var lastSave = Date.distantPast
    private var playing = false
    private var lastPosition: Double?
    private var skipTask: Task<Void, Never>?
    private var intervals: [SkipInterval] = []
    private(set) var skip: SkipInterval?
    private var autoSkipped: Set<String> = []
    /// Transport state for the custom controls.
    private(set) var position: Double = 0
    private(set) var duration: Double = 0
    private(set) var loaded = false
    private(set) var isPlaying = false
    private(set) var waiting = false
    private(set) var audioOptions: [AVMediaSelectionOption] = []
    private(set) var audioSelection: AVMediaSelectionOption?
    private(set) var embeddedCaptions: [AVMediaSelectionOption] = []
    private(set) var embeddedSelection: AVMediaSelectionOption?
    private var audioGroup: AVMediaSelectionGroup?
    private var legibleGroup: AVMediaSelectionGroup?
    private var media: Task<Void, Never>?
    private var timeControl: NSKeyValueObservation?
    /// Opening and ending ranges from AniSkip, for timeline markers.
    var segments: [SkipInterval] { intervals }
    var failedSources: [StreamCandidate] { failed }
    private var privateSession: Bool { !history.persistent }

    init(anime: Anime, episode: Int, history: History) {
        self.anime = anime
        self.episode = episode
        self.history = history
        let saved = history.checkpoint(for: anime)
        pendingResume = saved?.episode == episode ? saved?.position ?? 0 : 0
    }

    func start() {
        stop()
        failed = []
        candidates = []
        error = nil
        resolution = Task { [weak self, anime, episode] in
            guard !Task.isCancelled else { return }
            do {
                let streams = try await StreamResolver.shared.resolve(
                    title: anime.name, anilistId: anime.id, episode: episode, query: anime.title.romaji,
                    aliases: anime.aliases, expectedEpisodes: anime.episodes, format: anime.format,
                    recordHealth: self?.privateSession != true
                ) { [weak self] ready in
                    if !Task.isCancelled { self?.receive(ready) }
                }
                guard !Task.isCancelled else { return }
                self?.receive(streams)
                if self?.current == nil { self?.error = "No playable source found for this episode." }
                self?.resolution = nil
            } catch {
                guard !Task.isCancelled else { return }
                self?.resolution = nil
                self?.error = "Couldn’t find a stream. Check your modules and try again."
            }
        }
    }

    private func receive(_ streams: [StreamCandidate]) {
        candidates = streams.filter(\.isDirectVideo)
        let available = candidates.filter { !failed.contains($0) }
        let quality = DownloadCoordinator.shared.currentSettings().preferredQuality
        if current == nil, let first = StreamCandidate.preferred(available, quality: quality, lowData: defaults.bool(forKey: "lowData")) {
            play(first)
        }
    }

    private static func isAllowedLocalTestURL(_ url: URL) -> Bool {
        #if DEBUG
        return url.scheme?.lowercased() == "http" && url.host == "127.0.0.1"
        #else
        return false
        #endif
    }

    func play(_ stream: StreamCandidate, alternatives: [StreamCandidate]? = nil) {
        guard stream.url.isFileURL || stream.isDirectVideo || Self.isAllowedLocalTestURL(stream.url) else {
            error = "Choose a direct video stream."
            return
        }
        if let alternatives {
            candidates = alternatives.filter { $0.url.isFileURL || $0.isDirectVideo || Self.isAllowedLocalTestURL($0.url) }
        }
        detach()
        error = nil
        ended = false
        userPaused = false
        current = stream
        loaded = false
        let asset = AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": stream.headers])
        let item = AVPlayerItem(asset: asset)
        if defaults.bool(forKey: "lowData") {
            item.preferredPeakBitRate = 1_500_000
            item.preferredMaximumResolution = CGSize(width: 854, height: 480)
        }
        if defaults.bool(forKey: "bufferAhead") { item.preferredForwardBufferDuration = 60 }
        player.defaultRate = speed
        player.replaceCurrentItem(with: item)
        status = item.observe(\.status, options: [.initial, .new]) { [weak self, weak item] _, _ in
            Task { @MainActor in
                guard let self, let item, self.player.currentItem === item else { return }
                switch item.status {
                case .readyToPlay: self.ready(item, stream: stream)
                case .failed: self.fail(stream)
                default: break
                }
            }
        }
        if !stream.url.isFileURL {
            scheduleStartupTimeout(for: stream, item: item)
        }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self, weak item] time in
            MainActor.assumeIsolated {
                guard let self, let item, self.player.currentItem === item else { return }
                self.tick(time.seconds)
            }
        }
        timeControl = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            Task { @MainActor in
                guard let self else { return }
                self.isPlaying = status != .paused
                self.waiting = status == .waitingToPlayAtSpecifiedRate
                if status == .waitingToPlayAtSpecifiedRate, self.loaded, !self.ended, !self.userPaused, let current = self.current, !current.url.isFileURL {
                    self.scheduleStallRecovery(for: current)
                } else if status == .playing || status == .paused {
                    self.stallTask?.cancel()
                    self.stallTask = nil
                    if status == .playing { self.stallAttempts = 0 }
                }
            }
        }
        stallObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.playbackStalledNotification, object: item, queue: .main) { [weak self, weak item] _ in
            MainActor.assumeIsolated {
                guard let self, let item, self.player.currentItem === item, !self.userPaused, !self.ended,
                      self.player.timeControlStatus != .paused, let current = self.current, !current.url.isFileURL else { return }
                self.scheduleStallRecovery(for: current)
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self, weak item] _ in
            MainActor.assumeIsolated {
                guard let self, let item, self.player.currentItem === item else { return }
                self.save(finished: true)
                self.ended = true
            }
        }
    }

    private func ready(_ item: AVPlayerItem, stream: StreamCandidate) {
        startupTask?.cancel()
        startupTask = nil
        loaded = true
        if item.duration.seconds.isFinite { duration = item.duration.seconds }
        media = Task { [weak self] in
            let audible = try? await item.asset.loadMediaSelectionGroup(for: .audible)
            let legible = try? await item.asset.loadMediaSelectionGroup(for: .legible)
            guard !Task.isCancelled, let self, self.player.currentItem === item else { return }
            self.audioGroup = audible
            self.audioOptions = audible?.options ?? []
            self.audioSelection = audible.flatMap { item.currentMediaSelection.selectedMediaOption(in: $0) }
            self.legibleGroup = legible
            self.embeddedCaptions = legible?.options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) } ?? []
            self.embeddedSelection = legible.flatMap { item.currentMediaSelection.selectedMediaOption(in: $0) }
        }
        let target = pendingResume
        if target > 0, target < item.duration.seconds {
            player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak item] _ in
                Task { @MainActor in
                    guard let self, let item, self.player.currentItem === item else { return }
                    self.playing = true
                }
            }
        } else {
            playing = true
        }
        player.play()
        if !privateSession && !stream.url.isFileURL && anime.id > 0 {
            try? ModuleStore.shared.recordSuccess(id: stream.moduleId)
            try? ModuleStore.shared.setLastGoodModule(anilistId: anime.id, moduleId: stream.moduleId)
        }
        if let id = anime.idMal, !privateSession, !stream.url.isFileURL {
            skipTask = Task { [weak self, episode] in
                let intervals = await SkipInterval.load(id: id, episode: episode, duration: item.duration.seconds)
                guard !Task.isCancelled else { return }
                self?.intervals = intervals
            }
        }
        tracks = stream.subtitleTracks
        if tracks.isEmpty, let url = stream.subtitle {
            tracks = [SidecarSubtitle(url: url, label: "Subtitles")]
        }
        captions = Task { [weak self] in
            let group = try? await item.asset.loadMediaSelectionGroup(for: .legible)
            guard !Task.isCancelled, let self else { return }
            let embeddedOptions = group?.options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) } ?? []
            if let remembered = self.rememberedSubtitleChoice(for: stream.moduleId) {
                switch Self.matchSubtitlePreference(remembered, sidecars: self.tracks, embeddedLabels: embeddedOptions.map(\.displayName)) {
                case .off:
                    if let group { item.select(nil, in: group) }
                    self.embeddedSelection = nil
                    return
                case .sidecar(let track):
                    self.select(track, persist: false)
                    return
                case .embedded(let index):
                    if let group, embeddedOptions.indices.contains(index) {
                        item.select(embeddedOptions[index], in: group)
                        self.embeddedSelection = embeddedOptions[index]
                    }
                    return
                case .none:
                    break
                }
            }
            guard let first = self.tracks.first else { return }
            let embedded = !embeddedOptions.isEmpty
            let hint = SaizenCaptionPolicy.hint(fromStreamTitle: stream.title)
            if SaizenCaptionPolicy.shouldAutoEnableSidecar(hint: hint, hasRealEmbeddedCaptions: embedded) {
                self.select(first, persist: false)
            }
        }
    }

    enum SubtitlePreferenceMatch: Equatable {
        case off
        case sidecar(SidecarSubtitle)
        case embedded(Int)
        case none
    }

    static func subtitlePreferenceKey(moduleId: String) -> String {
        "subtitlePref.\(moduleId)"
    }

    static func matchSubtitlePreference(
        _ pref: String,
        sidecars: [SidecarSubtitle],
        embeddedLabels: [String]
    ) -> SubtitlePreferenceMatch {
        if pref == "off" { return .off }
        if pref.hasPrefix("sidecar:") {
            let label = String(pref.dropFirst("sidecar:".count))
            if let exact = sidecars.first(where: { $0.label.caseInsensitiveCompare(label) == .orderedSame }) {
                return .sidecar(exact)
            }
        }
        if pref.hasPrefix("embedded:") {
            let label = String(pref.dropFirst("embedded:".count))
            if let idx = embeddedLabels.firstIndex(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
                return .embedded(idx)
            }
        }
        return .none
    }

    private func rememberedSubtitleChoice(for moduleId: String) -> String? {
        guard !privateSession, !moduleId.isEmpty else { return nil }
        return defaults.string(forKey: Self.subtitlePreferenceKey(moduleId: moduleId))
    }

    private func saveSubtitleChoice(_ value: String) {
        guard !privateSession, let moduleId = current?.moduleId, !moduleId.isEmpty else { return }
        defaults.set(value, forKey: Self.subtitlePreferenceKey(moduleId: moduleId))
    }

    private func bufferedEnd(of item: AVPlayerItem?, near position: Double) -> Double {
        guard let item else { return 0 }
        var coveringEnd: Double?
        var furthest = 0.0
        for value in item.loadedTimeRanges {
            let range = value.timeRangeValue
            let start = range.start.seconds
            let end = start + range.duration.seconds
            guard start.isFinite, end.isFinite else { continue }
            if end > furthest { furthest = end }
            if position >= start - 0.5 && position <= end + 0.5 {
                coveringEnd = max(coveringEnd ?? end, end)
            }
        }
        return coveringEnd ?? furthest
    }

    private func scheduleStartupTimeout(for stream: StreamCandidate, item: AVPlayerItem) {
        startupTask?.cancel()
        let timeout = startupTimeout
        let token = UUID()
        startupTaskToken = token
        startupTask = Task { [weak self, weak item] in
            guard let self else { return }
            defer { if self.startupTaskToken == token { self.startupTask = nil } }
            do {
                try await Task.sleep(for: timeout)
            } catch {
                return
            }
            guard !Task.isCancelled, self.startupTaskToken == token, let item,
                  self.current == stream, self.player.currentItem === item,
                  !self.loaded, !self.ended, !self.userPaused, item.status == .unknown else { return }
            self.fail(stream)
        }
    }

    private func scheduleStallRecovery(for stream: StreamCandidate) {
        guard stallTask == nil, !userPaused else { return }
        let interval = stallCheckInterval
        let limit = max(1, maxStalledChecks)
        let token = UUID()
        stallTaskToken = token
        stallTask = Task { [weak self] in
            guard let self else { return }
            defer { if self.stallTaskToken == token { self.stallTask = nil } }
            var lastPos = self.player.currentTime().seconds
            if !lastPos.isFinite { lastPos = self.position }
            var lastBuf = self.bufferedEnd(of: self.player.currentItem, near: lastPos)

            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: interval)
                } catch {
                    return
                }
                guard !Task.isCancelled, self.stallTaskToken == token, self.current == stream, !self.ended, !self.userPaused else { return }
                guard self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate else {
                    if self.player.timeControlStatus == .playing { self.stallAttempts = 0 }
                    return
                }
                let nowPos = self.player.currentTime().seconds
                let effectivePos = nowPos.isFinite ? nowPos : self.position
                let nowBuf = self.bufferedEnd(of: self.player.currentItem, near: effectivePos)
                let stillLoading = (effectivePos > lastPos + 0.05) || (nowBuf > lastBuf + 0.05)
                if stillLoading {
                    self.stallAttempts = 0
                    lastPos = effectivePos
                    lastBuf = nowBuf
                    continue
                }
                self.stallAttempts += 1
                if self.stallAttempts >= limit {
                    if effectivePos > 0 {
                        self.pendingResume = effectivePos
                    }
                    self.fail(stream)
                    return
                }
            }
        }
    }

    private func fail(_ stream: StreamCandidate) {
        failed.append(stream)
        if let next = candidates.first(where: { !failed.contains($0) }) {
            play(next)
        } else {
            detach()
            if resolution == nil { error = "Playback failed. Try another source." }
        }
    }

    func select(_ track: SidecarSubtitle?, persist: Bool = true) {
        captions?.cancel()
        selectedTrack = track
        cues = []
        subtitle = ""
        subtitleFailed = false
        if persist {
            saveSubtitleChoice(track.map { "sidecar:\($0.label)" } ?? "off")
        }
        guard let track, let current, let item = player.currentItem else { return }
        captions = Task { [weak self] in
            do {
                let text: String
                if track.url.isFileURL {
                    let data = try Data(contentsOf: track.url)
                    guard let decoded = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
                    text = decoded
                } else {
                    var request = URLRequest(url: track.url, timeoutInterval: 15)
                    if track.url.host == current.url.host {
                        request.allHTTPHeaderFields = current.headers
                    }
                    let (data, response) = try await URLSession.shared.data(for: request)
                    guard (response as? HTTPURLResponse)?.statusCode == 200,
                          let decoded = String(data: data, encoding: .utf8) else { throw URLError(.badServerResponse) }
                    text = decoded
                }
                let parsed = SaizenCaptionPolicy.parseWebVTT(text)
                guard !parsed.isEmpty else { throw URLError(.cannotDecodeContentData) }
                guard !Task.isCancelled, let self else { return }
                if let group = try? await item.asset.loadMediaSelectionGroup(for: .legible) {
                    guard !Task.isCancelled else { return }
                    item.select(nil, in: group)
                    self.embeddedSelection = nil
                }
                self.cues = parsed
            } catch {
                if !Task.isCancelled { self?.subtitleFailed = true }
            }
        }
    }

    func clickSeek(count: Int, left: Bool) {
        guard defaults.object(forKey: "gestureSeek") as? Bool ?? true, count == 2 || count == 3 else { return }
        let seconds = defaults.object(forKey: count == 2 ? "doubleSeek" : "tripleSeek") as? Int ?? (count == 2 ? 10 : 30)
        if seconds > 0 { seek(by: Double(left ? -seconds : seconds)) }
    }

    func seek(by offset: Double) {
        guard let duration = player.currentItem?.duration.seconds, duration.isFinite,
              player.currentTime().seconds.isFinite else { return }
        let target = max(0, min(duration, player.currentTime().seconds + offset))
        seek(to: target)
    }

    func seek(to seconds: Double) {
        guard let duration = player.currentItem?.duration.seconds, duration.isFinite else { return }
        let target = max(0, min(duration, seconds))
        position = target
        if ended && target < duration - 1 { ended = false }
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func togglePlay() {
        guard player.currentItem != nil else { return }
        if player.timeControlStatus == .paused {
            userPaused = false
            if ended { seek(to: 0); ended = false }
            player.rate = speed
        } else {
            userPaused = true
            stallTask?.cancel()
            stallTask = nil
            player.pause()
            save()
        }
    }

    /// Heights offered by the sources found for this episode, highest first.
    var qualities: [Int] {
        Array(Set(candidates.map { StreamResolver.parseQuality($0.quality ?? $0.title) }.filter { $0 > 0 })).sorted(by: >)
    }

    var currentHeight: Int? {
        current.map { StreamResolver.parseQuality($0.quality ?? $0.title) }.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Switches to a source with this height, preferring the current source's module.
    func play(height: Int) {
        let matches = candidates.filter { StreamResolver.parseQuality($0.quality ?? $0.title) == height && !failed.contains($0) }
        guard let next = matches.first(where: { $0.moduleId == current?.moduleId }) ?? matches.first, next != current else { return }
        play(next)
    }

    func selectAudio(_ option: AVMediaSelectionOption) {
        guard let group = audioGroup, let item = player.currentItem else { return }
        item.select(option, in: group)
        audioSelection = option
    }

    /// Chooses a caption track that is part of the video, turning off any separate subtitle file.
    func selectEmbedded(_ option: AVMediaSelectionOption?) {
        select(nil, persist: false)
        saveSubtitleChoice(option.map { "embedded:\($0.displayName)" } ?? "off")
        guard let group = legibleGroup, let item = player.currentItem else { return }
        item.select(option, in: group)
        embeddedSelection = option
    }

    func skipSegment() {
        guard let skip else { return }
        player.seek(to: CMTime(seconds: skip.interval.endTime, preferredTimescale: 600))
        self.skip = nil
    }

    private func tick(_ seconds: Double) {
        if seconds.isFinite { position = seconds }
        if let length = player.currentItem?.duration.seconds, length.isFinite, length > 0, length != duration { duration = length }
        guard playing, !ended, seconds.isFinite else { return }
        skip = intervals.first { $0.interval.startTime <= seconds && seconds < $0.interval.endTime }
        if let skip, defaults.bool(forKey: "autoSkip"), autoSkipped.insert(skip.skipType).inserted {
            skipSegment()
        }
        let text = cues.first(where: { $0.start <= seconds && seconds < $0.end })?.text ?? ""
        if text != subtitle { subtitle = text }
        if Date().timeIntervalSince(lastSave) >= 5 || player.timeControlStatus == .paused {
            save()
        }
    }

    private func save(finished: Bool = false) {
        guard playing, !ended, let duration = player.currentItem?.duration.seconds else { return }
        let position = player.currentTime().seconds
        guard position.isFinite, position > 0, duration.isFinite, duration > 0 else { return }
        guard finished || position != lastPosition else { return }
        let replay = pendingResume == 0
        pendingResume = position
        lastPosition = position
        history.record(Checkpoint(anime: anime, episode: episode, position: position, duration: duration),
                       finished: finished, replay: replay)
        lastSave = Date()
    }

    func stop() {
        resolution?.cancel()
        resolution = nil
        detach()
    }

    private func detach() {
        save()
        playing = false
        lastPosition = nil
        skipTask?.cancel()
        intervals = []
        skip = nil
        captions?.cancel()
        media?.cancel()
        media = nil
        timeControl?.invalidate()
        timeControl = nil
        status?.invalidate()
        status = nil
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        if let stallObserver { NotificationCenter.default.removeObserver(stallObserver) }
        stallObserver = nil
        stallTask?.cancel()
        stallTask = nil
        stallAttempts = 0
        startupTask?.cancel()
        startupTask = nil
        player.pause()
        if let existing = player.currentItem {
            existing.cancelPendingSeeks()
            existing.asset.cancelLoading()
        }
        player.replaceCurrentItem(with: nil)
        current = nil
        loaded = false
        isPlaying = false
        waiting = false
        position = 0
        duration = 0
        audioGroup = nil
        legibleGroup = nil
        audioOptions = []
        audioSelection = nil
        embeddedCaptions = []
        embeddedSelection = nil
        select(nil, persist: false)
        tracks = []
    }
}

struct SkipInterval: Decodable {
    struct Times: Decodable {
        let startTime: Double
        let endTime: Double
    }
    private struct Response: Decodable { let results: [SkipInterval]? }
    let skipType: String
    let interval: Times

    static func load(id: Int, episode: Int, duration: Double) async -> [SkipInterval] {
        guard id > 0, duration.isFinite, duration > 0, duration < 86400,
              let url = URL(string: "https://api.aniskip.com/v2/skip-times/\(id)/\(episode)?types=op&types=ed&episodeLength=\(Int(duration.rounded()))") else { return [] }
        let request = URLRequest(url: url, timeoutInterval: 8)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let results = try? JSONDecoder().decode(Response.self, from: data).results else { return [] }
        return results.filter {
            ["op", "ed"].contains($0.skipType) && $0.interval.startTime >= 0 &&
            $0.interval.endTime > $0.interval.startTime && $0.interval.endTime <= duration
        }
    }
}
