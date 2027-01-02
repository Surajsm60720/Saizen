import Foundation
#if canImport(UIKit)
import UIKit
#endif

public enum StreamResolverError: Error, LocalizedError {
  case noEnabledModules
  case noCandidates
  case allPlaybackFailed([String])

  public var errorDescription: String? {
    switch self {
    case .noEnabledModules:
      return "No enabled stream modules. Install one in Settings → Modules."
    case .noCandidates:
      return "No stream candidates from enabled modules"
    case .allPlaybackFailed(let failures):
      return "All stream candidates failed playback: \(failures.joined(separator: " | "))"
    }
  }
}

#if canImport(UIKit)
/// Playback spawn options for `playBest` / `resolveAndPlay` (mirrors Cap `SpawnPlayerOptions` minus URL).
public struct SpawnContext: Sendable {
  public var title: String?
  public var idMal: Int?
  public var playerHint: PlayerHint
  public var options: PlayerSessionOptions

  public init(
    title: String? = nil,
    idMal: Int? = nil,
    playerHint: PlayerHint = .avplayer,
    options: PlayerSessionOptions = .empty
  ) {
    self.title = title
    self.idMal = idMal
    self.playerHint = playerHint
    self.options = options
  }
}

#endif
/// Caches per-module show search + episode lists for batch offline queue (avoids 9× search per ep).
private final class ShowResolveCache: @unchecked Sendable {
  static let shared = ShowResolveCache()

  private struct Entry<T> {
    var value: T
    var at: Date
  }

  private let lock = NSLock()
  private var showURLs: [String: Entry<String>] = [:]
  private var episodeLists: [String: Entry<[[String: Any]]>] = [:]
  private var episodeStreams: [String: Entry<[StreamCandidate]>] = [:]
  private let ttl: TimeInterval = 600
  private let streamTTL: TimeInterval = 180

  private func showKey(moduleId: String, query: String) -> String {
    "\(moduleId)|\(query.lowercased())"
  }

  private func episodeKey(moduleId: String, showURL: String) -> String {
    "\(moduleId)|\(showURL)"
  }

  private func streamKey(moduleId: String, showURL: String, episode: Int) -> String {
    "\(moduleId)|\(showURL)|\(episode)"
  }

  func cachedStreams(moduleId: String, showURL: String, episode: Int) -> [StreamCandidate]? {
    lock.lock(); defer { lock.unlock() }
    let key = streamKey(moduleId: moduleId, showURL: showURL, episode: episode)
    guard let entry = episodeStreams[key], Date().timeIntervalSince(entry.at) < streamTTL else { return nil }
    return entry.value
  }

  func storeStreams(moduleId: String, showURL: String, episode: Int, streams: [StreamCandidate]) {
    guard !streams.isEmpty else { return }
    lock.lock()
    episodeStreams[streamKey(moduleId: moduleId, showURL: showURL, episode: episode)] = Entry(value: streams, at: Date())
    lock.unlock()
  }

  func cachedShowURL(moduleId: String, query: String) -> String? {
    lock.lock(); defer { lock.unlock() }
    let key = showKey(moduleId: moduleId, query: query)
    guard let entry = showURLs[key], Date().timeIntervalSince(entry.at) < ttl else { return nil }
    return entry.value
  }

  func storeShowURL(moduleId: String, query: String, url: String) {
    lock.lock()
    showURLs[showKey(moduleId: moduleId, query: query)] = Entry(value: url, at: Date())
    lock.unlock()
  }

  func cachedEpisodes(moduleId: String, showURL: String) -> [[String: Any]]? {
    lock.lock(); defer { lock.unlock() }
    let key = episodeKey(moduleId: moduleId, showURL: showURL)
    guard let entry = episodeLists[key], Date().timeIntervalSince(entry.at) < ttl else { return nil }
    return entry.value
  }

  func storeEpisodes(moduleId: String, showURL: String, episodes: [[String: Any]]) {
    lock.lock()
    episodeLists[episodeKey(moduleId: moduleId, showURL: showURL)] = Entry(value: episodes, at: Date())
    lock.unlock()
  }
}

/// Lookups that started before an episode was chosen. A scan joins them instead of repeating them.
private final class Preparing: @unchecked Sendable {
  static let shared = Preparing()
  private let lock = NSLock()
  private var tasks: [String: (id: UUID, task: Task<Void, Never>)] = [:]

  func start(_ module: String, _ show: String, _ work: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
    let key = module + "|" + show, id = UUID()
    return lock.withLock {
      if let running = tasks[key] { return running.task }
      let task = Task(priority: .utility) {
        await work()
        self.lock.withLock { if self.tasks[key]?.id == id { self.tasks[key] = nil } }
      }
      tasks[key] = (id, task)
      return task
    }
  }

  /// Returns when the lookup ends or the caller is cancelled. The lookup itself goes on, because the
  /// next scan of the same title may be waiting for it too.
  func wait(_ module: String, _ show: String) async {
    guard let task = lock.withLock({ tasks[module + "|" + show]?.task }) else { return }
    let (finished, end) = AsyncStream<Void>.makeStream()
    Task { await task.value; end.finish() }
    for await _ in finished {}
  }

  func stop() {
    let running = lock.withLock { defer { tasks = [:] }; return tasks.values.map(\.task) }
    running.forEach { $0.cancel() }
  }
}

/// Fan-out enabled modules → rank `StreamCandidate`s → play with AVPlayer fallback.
public final class StreamResolver: @unchecked Sendable {
  public static let shared = StreamResolver()

  private init() {
    #if DEBUG
    Self.runRankingSelfChecks()
    #endif
  }

  // MARK: - Ranking

  /// Stable ranking:
  /// Recent reliability, previous success, measured height, transport and manual order.
  public static func rankCandidates(_ candidates: [StreamCandidate], lastGood: String?) -> [StreamCandidate] {
    let scores = reliability(candidates.map(\.moduleId))
    return candidates.enumerated().sorted { lhs, rhs in
      let (li, a) = lhs
      let (ri, b) = rhs

      let scoreA = scores[a.moduleId, default: 0.5]
      let scoreB = scores[b.moduleId, default: 0.5]
      if scoreA != scoreB { return scoreA > scoreB }

      let goodA = lastGood.map { a.moduleId == $0 } ?? false
      let goodB = lastGood.map { b.moduleId == $0 } ?? false
      if goodA != goodB { return goodA && !goodB }

      let qA = parseQuality(a.quality)
      let qB = parseQuality(b.quality)
      if qA != qB { return qA > qB }

      if a.kind != b.kind { return kindRank(a.kind) < kindRank(b.kind) }
      return li < ri
    }.map(\.element)
  }

  public static func parseQuality(_ raw: String?) -> Int {
    guard let raw, !raw.isEmpty else { return 0 }
    if raw.lowercased().contains("4k") { return 2160 }
    let digits = raw.filter(\.isNumber)
    if let n = Int(digits), n > 0 { return n }
    let lower = raw.lowercased()
    if lower.contains("4k") || lower.contains("2160") { return 2160 }
    if lower.contains("1080") || lower.contains("fhd") { return 1080 }
    if lower.contains("720") || lower.contains("hd") { return 720 }
    if lower.contains("480") || lower.contains("sd") { return 480 }
    return 0
  }

  private static func kindRank(_ kind: StreamKind) -> Int {
    switch kind {
    case .hls: return 0
    case .mp4: return 1
    case .other: return 2
    }
  }

  // MARK: - Resolve

  private static let concurrentModules = 8
  /// One slow source may use this long before the scan moves on without it.
  private static let moduleLimit: Double = 20

  /// False when the time ran out first.
  private static func withLimit(seconds: Double, _ work: @escaping @Sendable () async -> Void) async -> Bool {
    await withTaskGroup(of: Bool.self) { group in
      group.addTask { await work(); return true }
      group.addTask { try? await Task.sleep(for: .seconds(seconds)); return false }
      let finished = await group.next() ?? true
      group.cancelAll()
      return finished
    }
  }

  /// Finds the show and its episodes on the most reliable sources while someone is still reading the
  /// title page. Choosing an episode then only has to ask for the video.
  public func prepare(
    title: String, anilistId: Int, query: String?, aliases: [String] = [],
    expectedEpisodes: Int? = nil, format: String? = nil
  ) async {
    let lookup = ShowLookup(title, query: query, aliases: aliases, expected: expectedEpisodes, format: format, id: anilistId)
    let modules = Self.orderModulesForDownload(Self.enabledModules(allowNsfw: false),
                                               lastGood: ModuleStore.shared.lastGoodModule(anilistId: anilistId))
    let tasks = modules.prefix(4).map { module in
      Preparing.shared.start(module.id, lookup.cacheKey) {
        _ = await Self.withLimit(seconds: Self.moduleLimit) {
          _ = await Self.resolveOnModule(module, lookup: lookup, episodes: [], recordHealth: false)
        }
      }
    }
    for task in tasks { await task.value }
  }

  /// Ends lookups for a title that was left, or that would compete with a playing video.
  public func stopPreparing() { Preparing.shared.stop() }

  private static func enabledModules(allowNsfw: Bool) -> [InstalledModule] {
    ModuleStore.shared.list().filter { module in
      guard module.enabled else { return false }
      if module.nsfw && !allowNsfw { return false }
      return true
    }
  }

  public func resolve(
    title: String,
    anilistId: Int,
    episode: Int,
    query: String?,
    aliases: [String] = [],
    expectedEpisodes: Int? = nil,
    format: String? = nil,
    allowNsfw: Bool = false,
    recordHealth: Bool = true,
    onReady: (@MainActor ([StreamCandidate]) -> Void)? = nil
  ) async throws -> [StreamCandidate] {
    let modules = Self.enabledModules(allowNsfw: allowNsfw)
    guard !modules.isEmpty else { throw StreamResolverError.noEnabledModules }

    let lookup = ShowLookup(title, query: query, aliases: aliases, expected: expectedEpisodes, format: format, id: anilistId)

    let previous = ModuleStore.shared.lastGoodModule(anilistId: anilistId)
    let found = FoundStreams(count: modules.count) { streams in
      await onReady?(Self.rankCandidates(streams, lastGood: previous))
    }
    // Most reliable first, a few at a time, so a long list of sources can't flood a slow connection.
    let rank = Dictionary(uniqueKeysWithValues: Self.orderModulesForDownload(modules, lastGood: previous)
      .enumerated().map { ($1.id, $0) })
    var waiting = modules.indices.sorted { rank[modules[$0].id, default: 0] < rank[modules[$1].id, default: 0] }
    await withTaskGroup(of: Void.self) { group in
      func startNext() {
        guard !waiting.isEmpty, !Task.isCancelled else { return }
        let index = waiting.removeFirst()
        group.addTask {
          await Preparing.shared.wait(modules[index].id, lookup.cacheKey)
          let finished = await Self.withLimit(seconds: Self.moduleLimit) {
            _ = await Self.resolveOnModule(modules[index], lookup: lookup, episodes: [episode], recordHealth: recordHealth) {
              await found.add($0, at: index)
            }
          }
          // A source that never answers has to lose its place at the front.
          if !finished, recordHealth, !Task.isCancelled {
            ModuleHealth.shared.record(modules[index].id, "error", incomplete: false, height: 0)
          }
        }
      }
      for _ in 0..<Self.concurrentModules { startNext() }
      while await group.next() != nil { startNext() }
    }
    let buckets = await found.finish()

    let collected = buckets.flatMap { $0 }
    let lastGood = ModuleStore.shared.lastGoodModule(anilistId: anilistId)
    let ranked = Self.rankCandidates(collected, lastGood: lastGood)
    NSLog(
      "[Saizen] StreamResolver resolve anilistId=%d ep=%d modules=%d candidates=%d ranked=%d lastGood=%@",
      anilistId,
      episode,
      modules.count,
      collected.count,
      ranked.count,
      lastGood ?? "-"
    )
    return ranked
  }

  /// Download path: try lastGood module first, then others sequentially — stop at first module with streams.
  public func resolveForDownload(
    title: String,
    anilistId: Int,
    episode: Int,
    query: String?,
    aliases: [String] = [],
    expectedEpisodes: Int? = nil,
    format: String? = nil,
    allowNsfw: Bool = false
  ) async throws -> [StreamCandidate] {
    let modules = Self.enabledModules(allowNsfw: allowNsfw)
    guard !modules.isEmpty else { throw StreamResolverError.noEnabledModules }

    let lookup = ShowLookup(title, query: query, aliases: aliases, expected: expectedEpisodes, format: format, id: anilistId)
    let lastGood = ModuleStore.shared.lastGoodModule(anilistId: anilistId)
    let ordered = Self.orderModulesForDownload(modules, lastGood: lastGood)

    var collected: [StreamCandidate] = []
    for module in ordered {
      let found = await Self.resolveOnModule(module, lookup: lookup, episodes: [episode])[episode] ?? []
      if !found.isEmpty {
        collected = found
        break
      }
    }

    let ranked = Self.rankCandidates(collected, lastGood: lastGood)
    NSLog(
      "[Saizen] StreamResolver resolveForDownload anilistId=%d ep=%d tried=%d candidates=%d lastGood=%@",
      anilistId,
      episode,
      ordered.count,
      ranked.count,
      lastGood ?? "-"
    )
    return ranked
  }

  /// Batch offline queue: one show lookup per module, then only `extractStreamUrl` per episode.
  public func resolveBatchForDownload(
    title: String,
    anilistId: Int,
    episodes: [Int],
    query: String?,
    aliases: [String] = [],
    expectedEpisodes: Int? = nil,
    format: String? = nil,
    allowNsfw: Bool = false
  ) async throws -> [[String: Any]] {
    let results = try await resolveDownloadCandidates(title: title, anilistId: anilistId, episodes: episodes,
      query: query, aliases: aliases, expectedEpisodes: expectedEpisodes, format: format, allowNsfw: allowNsfw)
    return results.keys.sorted().map { episode in
      ["episode": episode, "candidates": (results[episode] ?? []).map(Self.encodeCandidateDict)]
    }
  }

  public func resolveDownloadCandidates(
    title: String, anilistId: Int, episodes: [Int], query: String?, aliases: [String],
    expectedEpisodes: Int?, format: String?, allowNsfw: Bool = false, recordHealth: Bool = true
  ) async throws -> [Int: [StreamCandidate]] {
    let modules = Self.enabledModules(allowNsfw: allowNsfw)
    guard !modules.isEmpty else { throw StreamResolverError.noEnabledModules }
    let wanted = episodes.filter { $0 > 0 }
    guard !wanted.isEmpty else { throw StreamResolverError.noCandidates }

    let lookup = ShowLookup(title, query: query, aliases: aliases, expected: expectedEpisodes, format: format, id: anilistId)
    let lastGood = ModuleStore.shared.lastGoodModule(anilistId: anilistId)
    let ordered = Self.orderModulesForDownload(modules, lastGood: lastGood)

    var remaining = Set(wanted)
    var results: [Int: [StreamCandidate]] = [:]
    for module in ordered where !remaining.isEmpty {
      let matches = await Self.resolveOnModule(module, lookup: lookup, episodes: remaining.sorted(), recordHealth: recordHealth)
      for (episode, candidates) in matches {
        remaining.remove(episode)
        results[episode] = Self.rankCandidates(candidates, lastGood: lastGood)
      }
    }
    guard !results.isEmpty else { throw StreamResolverError.noCandidates }
    return results
  }

  private static func orderModulesForDownload(
    _ modules: [InstalledModule], lastGood: String?
  ) -> [InstalledModule] {
    let scores = reliability(modules.map(\.id))
    return modules.sorted { a, b in
      if (a.id == lastGood) != (b.id == lastGood) { return a.id == lastGood }
      return scores[a.id, default: 0.5] > scores[b.id, default: 0.5]
    }
  }

  private static func reliability(_ ids: [String]) -> [String: Double] {
    Dictionary(uniqueKeysWithValues: Set(ids).map { ($0, ModuleHealth.shared.score($0)) })
  }

  private static func encodeCandidateDict(_ candidate: StreamCandidate) -> [String: Any] {
    var d: [String: Any] = [
      "url": candidate.url.absoluteString,
      "moduleId": candidate.moduleId,
      "kind": candidate.kind.rawValue
    ]
    if let quality = candidate.quality { d["quality"] = quality }
    if candidate.incomplete == true { d["incomplete"] = true }
    if let title = candidate.title { d["title"] = title }
    if !candidate.headers.isEmpty { d["headers"] = candidate.headers }
    if let subtitle = candidate.subtitle { d["subtitle"] = subtitle.absoluteString }
    return d
  }

#if canImport(UIKit)
  public func playBest(
    title: String,
    anilistId: Int,
    episode: Int,
    query: String?,
    aliases: [String] = [],
    expectedEpisodes: Int? = nil,
    format: String? = nil,
    presenter: UIViewController,
    spawn: SpawnContext,
    allowNsfw: Bool = false
  ) async throws -> StreamCandidate {
    let candidates = try await resolve(
      title: title,
      anilistId: anilistId,
      episode: episode,
      query: query, aliases: aliases, expectedEpisodes: expectedEpisodes, format: format,
      allowNsfw: allowNsfw
    )
    guard let candidate = candidates.first else { throw StreamResolverError.noCandidates }
    let displayTitle = spawn.title
      ?? candidate.title
      ?? title
    let context = PlaybackContext(
      anilistId: anilistId,
      episode: episode,
      idMal: spawn.idMal,
      options: spawn.options
    )

    await MainActor.run {
      let top = Self.topPresenter(from: presenter)
      PlayerRouter.present(
        from: top,
        url: candidate.url,
        hint: spawn.playerHint,
        title: displayTitle,
        context: context,
        headers: candidate.headers,
        subtitleURL: candidate.subtitle,
        subtitleTracks: candidate.subtitleTracks,
        streamTitle: candidate.title
      )
    }

    do {
      try ModuleStore.shared.recordSuccess(id: candidate.moduleId)
      try ModuleStore.shared.setLastGoodModule(anilistId: anilistId, moduleId: candidate.moduleId)
    } catch {
      NSLog(
        "[Saizen] StreamResolver success bookkeeping failed: %@",
        error.localizedDescription
      )
    }

    NSLog(
      "[Saizen] StreamResolver playBest ok module=%@ kind=%@ url=%@",
      candidate.moduleId,
      candidate.kind.rawValue,
      candidate.url.absoluteString
    )
    return candidate
  }

#endif
  // MARK: - Per-module chain

  static func resolveOnModule(
    _ module: InstalledModule, lookup: ShowLookup, episodes: [Int], recordHealth: Bool = true,
    onFound: (@Sendable ([StreamCandidate]) async -> Void)? = nil
  ) async -> [Int: [StreamCandidate]] {
    let id = module.id
    // A scan that was stopped says nothing about the source.
    func record(_ outcome: String, incomplete: Bool = false, height: Int = 0) {
      guard recordHealth, !Task.isCancelled else { return }
      ModuleHealth.shared.record(id, outcome, incomplete: incomplete, height: height)
    }
    let cache = ShowResolveCache.shared
    do {
      let source = try await ModuleStore.shared.loadScriptSource(for: id)
      let session = try ModuleResolveSession(moduleId: id, scriptSource: source,
                                             baseURL: module.baseUrl.flatMap(URL.init(string:)))
      defer { session.teardown() }
      var show = cache.cachedShowURL(moduleId: id, query: lookup.cacheKey)
      if show == nil {
        let titles = Array(lookup.titles.prefix(4))
        if let first = titles.first { show = lookup.bestURL(try await session.searchResults(first)) }
        // Other spellings only when the main title finds nothing, and then all together.
        if show == nil, titles.count > 1 {
          let rows = await withTaskGroup(of: [[String: Any]].self) { group in
            for title in titles.dropFirst() {
              group.addTask { (try? await session.searchResults(title)) ?? [] }
            }
            return await group.reduce(into: []) { $0 += $1 }
          }
          show = lookup.bestURL(rows)
        }
      }
      guard let show else {
        record("noMatch")
        return [:]
      }
      let rows: [[String: Any]]
      if let cached = cache.cachedEpisodes(moduleId: id, showURL: show),
         episodes.allSatisfy({ pickEpisodeURL(from: cached, episode: $0) != nil }) {
        rows = cached
      } else {
        rows = try await session.extractEpisodes(show)
        if !rows.isEmpty {
          cache.storeShowURL(moduleId: id, query: lookup.cacheKey, url: show)
          cache.storeEpisodes(moduleId: id, showURL: show, episodes: rows)
        }
      }
      let incomplete = lookup.incomplete(rows)
      var results: [Int: [StreamCandidate]] = [:]
      for ep in episodes {
        if Task.isCancelled { break }
        if let cached = cache.cachedStreams(moduleId: id, showURL: show, episode: ep) {
          results[ep] = cached
          await onFound?(cached)
          continue
        }
        guard let url = pickEpisodeURL(from: rows, episode: ep) else {
          record("missing", incomplete: true)
          continue
        }
        do {
          let raw = try await session.extractStreamUrl(url)
          let verified = await verify(raw, incomplete: incomplete, onFound: onFound)
          guard !verified.isEmpty else {
            record(raw.isEmpty ? "empty" : "unavailable", incomplete: incomplete)
            continue
          }
          cache.storeStreams(moduleId: id, showURL: show, episode: ep, streams: verified)
          results[ep] = verified
          record("ready", incomplete: incomplete,
                        height: verified.map { parseQuality($0.quality) }.max() ?? 0)
        } catch {
          record("error", incomplete: incomplete)
        }
      }
      return results
    } catch {
      record("error")
      return [:]
    }
  }

  /// Opens episode 1 on one source and says what happened, for the Test buttons.
  static func check(_ module: InstalledModule, lookup: ShowLookup) async -> (ok: Bool, message: String) {
    let title = lookup.titles.first ?? "this title"
    let streams = await resolveOnModule(module, lookup: lookup, episodes: [1])[1] ?? []
    if !streams.isEmpty {
      // Some videos open without reporting their size.
      let height = streams.map { parseQuality($0.quality) }.max() ?? 0
      return (true, height > 0 ? "Works. Episode 1 opened at \(height)p." : "Works. Episode 1 opened.")
    }
    switch ModuleHealth.shared.snapshot(module.id)?["last"] as? String {
    case "noMatch": return (false, "Doesn’t have “\(title)”. Try another title.")
    case "missing": return (false, "Has “\(title)”, but not episode 1.")
    case "empty": return (false, "Found episode 1, but no video for it.")
    case "unavailable": return (false, "Found episode 1, but its video didn’t open.")
    default: return (false, "The source didn’t respond. Try again, or update it.")
    }
  }

  private static func verify(
    _ streams: [StreamCandidate], incomplete: Bool, onFound: (@Sendable ([StreamCandidate]) async -> Void)?
  ) async -> [StreamCandidate] {
    var verified: [Int: StreamCandidate] = [:]
    await withTaskGroup(of: (Int, StreamCandidate?).self) { group in
      var next = 0
      func start() {
        guard next < streams.count, !Task.isCancelled else { return }
        let index = next
        next += 1
        group.addTask {
          var candidate = streams[index]
          guard let probe = await StreamProbe.check(candidate) else { return (index, nil) }
          if probe.height > 0 { candidate.quality = "\(probe.height)p" }
          if probe.hls { candidate.kind = .hls }
          candidate.incomplete = incomplete
          return (index, candidate)
        }
      }
      for _ in 0..<6 { start() }
      while let (index, candidate) = await group.next() {
        if let candidate {
          verified[index] = candidate
          // Keep the module's own order.
          await onFound?(verified.sorted { $0.key < $1.key }.map(\.value))
        }
        start()
      }
    }
    return verified.sorted { $0.key < $1.key }.map(\.value)
  }

  private static func pickEpisodeURL(from episodes: [[String: Any]], episode: Int) -> String? {
    for item in episodes {
      if let n = intValue(item["number"]) ?? intValue(item["episode"]) ?? intValue(item["ep"]),
         n == episode,
         let url = (item["url"] as? String) ?? (item["href"] as? String),
         !url.isEmpty {
        return url
      }
    }
    // Index fallback only when the module omitted episode numbers entirely.
    // Never fall back to episodes[0] for a different requested episode — that
    // silently plays E01 when extractEpisodes returned a partial list.
    let anyNumbered = episodes.contains {
      $0["number"] != nil || $0["episode"] != nil || $0["ep"] != nil
    }
    if !anyNumbered, episode >= 1, episode <= episodes.count {
      if let url = (episodes[episode - 1]["url"] as? String) ?? (episodes[episode - 1]["href"] as? String),
         !url.isEmpty {
        return url
      }
    }
    return nil
  }

  private static func intValue(_ raw: Any?) -> Int? {
    if let i = raw as? Int { return i }
    if let value = raw as? String {
      let digits = value.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: #"(?i)^ep(?:isode)?[ .-]*"#, with: "", options: .regularExpression)
      if let number = Double(digits) { return Int(exactly: number) }
    }
    return nil
  }

#if canImport(UIKit)
  @MainActor
  private static func topPresenter(from root: UIViewController) -> UIViewController {
    var presenter = root
    while let presented = presenter.presentedViewController {
      presenter = presented
    }
    return presenter
  }

#endif
  private static func errorMessage(_ error: Error) -> String {
    if let localized = error as? LocalizedError, let description = localized.errorDescription {
      return description
    }
    return error.localizedDescription
  }

  #if DEBUG
  /// Table-driven ranking checks (brief example + a few extras).
  public static func runRankingSelfChecks() {
    func cand(moduleId: String, kind: StreamKind, quality: String?, orderHint: String) -> StreamCandidate {
      StreamCandidate(
        url: URL(string: "https://example.com/\(orderHint).m3u8")!,
        headers: [:],
        quality: quality,
        title: orderHint,
        moduleId: moduleId,
        kind: kind
      )
    }

    // Brief example: lastGood "modA", candidates: mp4@modB 1080, hls@modA 720, hls@modB 1080
    // expected: hls@modA 720, hls@modB 1080, mp4@modB 1080
    let input = [
      cand(moduleId: "modB", kind: .mp4, quality: "1080", orderHint: "mp4-b"),
      cand(moduleId: "modA", kind: .hls, quality: "720", orderHint: "hls-a"),
      cand(moduleId: "modB", kind: .hls, quality: "1080", orderHint: "hls-b")
    ]
    let ranked = rankCandidates(input, lastGood: "modA")
    let ids = ranked.map { "\($0.kind.rawValue)@\($0.moduleId) \($0.quality ?? "?")" }
    let expected = ["hls@modA 720", "hls@modB 1080", "mp4@modB 1080"]
    assert(ids == expected, "rankCandidates brief example failed: \(ids)")

    // Quality ordering when lastGood absent
    let qIn = [
      cand(moduleId: "m", kind: .hls, quality: "720", orderHint: "720"),
      cand(moduleId: "m", kind: .hls, quality: "1080", orderHint: "1080"),
      cand(moduleId: "m", kind: .hls, quality: "480", orderHint: "480")
    ]
    let qOut = rankCandidates(qIn, lastGood: nil).compactMap(\.quality)
    assert(qOut == ["1080", "720", "480"], "quality order failed: \(qOut)")

    // Stable module priority when kind+quality+lastGood tie
    let pIn = [
      cand(moduleId: "first", kind: .hls, quality: "1080", orderHint: "a"),
      cand(moduleId: "second", kind: .hls, quality: "1080", orderHint: "b")
    ]
    let pOut = rankCandidates(pIn, lastGood: nil).map(\.moduleId)
    assert(pOut == ["first", "second"], "stable order failed: \(pOut)")

    NSLog("[Saizen] StreamResolver ranking self-checks passed")
  }
  #endif
}

/// Collects verified streams per module and reports them in short batches, so a list doesn't
/// redraw for every single stream and the first pick can see its neighbours.
private actor FoundStreams {
  private var buckets: [[StreamCandidate]]
  private var pending: Task<Void, Never>?
  private let report: @Sendable ([StreamCandidate]) async -> Void

  init(count: Int, report: @escaping @Sendable ([StreamCandidate]) async -> Void) {
    buckets = Array(repeating: [], count: count)
    self.report = report
  }

  func add(_ streams: [StreamCandidate], at index: Int) {
    buckets[index] = streams
    guard pending == nil else { return }
    pending = Task {
      try? await Task.sleep(for: .milliseconds(200))
      guard !Task.isCancelled else { return }
      pending = nil
      await report(buckets.flatMap { $0 })
    }
  }

  func finish() -> [[StreamCandidate]] {
    pending?.cancel()
    return buckets
  }
}
