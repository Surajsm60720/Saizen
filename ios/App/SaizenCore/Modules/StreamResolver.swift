import AVFoundation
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
  private let ttl: TimeInterval = 600

  private func showKey(moduleId: String, query: String) -> String {
    "\(moduleId)|\(query.lowercased())"
  }

  private func episodeKey(moduleId: String, showURL: String) -> String {
    "\(moduleId)|\(showURL)"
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
    var pending = modules.count
    var buckets = Array(repeating: [StreamCandidate](), count: modules.count)

    await withTaskGroup(of: (Int, [StreamCandidate]).self) { group in
      for (index, module) in modules.enumerated() {
        group.addTask {
          let found = await Self.resolveOnModule(module, lookup: lookup, episodes: [episode], recordHealth: recordHealth)[episode] ?? []
          return (index, found)
        }
      }
      for await (index, found) in group {
        buckets[index] = found
        pending -= 1
        if pending > 0, !found.isEmpty {
          await onReady?(Self.rankCandidates(buckets.flatMap { $0 }, lastGood: previous))
        }
      }
    }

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
    _ module: InstalledModule, lookup: ShowLookup, episodes: [Int], recordHealth: Bool = true
  ) async -> [Int: [StreamCandidate]] {
    let id = module.id
    let health = recordHealth ? ModuleHealth.shared : nil
    let cache = ShowResolveCache.shared
    do {
      let source = try await ModuleStore.shared.loadScriptSource(for: id)
      let session = try ModuleResolveSession(moduleId: id, scriptSource: source,
                                             baseURL: module.baseUrl.flatMap(URL.init(string:)))
      defer { session.teardown() }
      var show = cache.cachedShowURL(moduleId: id, query: lookup.cacheKey)
      if show == nil {
        for title in lookup.titles.prefix(4) {
          if Task.isCancelled { return [:] }
          let rows = try await session.searchResults(title)
          if let url = lookup.bestURL(rows) {
            show = url
            break
          }
        }
      }
      guard let show else {
        health?.record(id, "noMatch")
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
        guard let url = pickEpisodeURL(from: rows, episode: ep) else {
          health?.record(id, "missing", incomplete: true)
          continue
        }
        do {
          let raw = try await session.extractStreamUrl(url)
          var verified = await verify(raw)
          guard !verified.isEmpty else {
            health?.record(id, raw.isEmpty ? "empty" : "unavailable", incomplete: incomplete)
            continue
          }
          for index in verified.indices { verified[index].incomplete = incomplete }
          results[ep] = verified
          health?.record(id, "ready", incomplete: incomplete,
                        height: verified.map { parseQuality($0.quality) }.max() ?? 0)
        } catch {
          health?.record(id, "error", incomplete: incomplete)
        }
      }
      return results
    } catch {
      health?.record(id, "error")
      return [:]
    }
  }

  private static func verify(_ streams: [StreamCandidate]) async -> [StreamCandidate] {
    var verified: [StreamCandidate] = []
    // Bound concurrent players per source and preserve the module's order.
    for start in stride(from: 0, to: streams.count, by: 2) {
      if Task.isCancelled { break }
      await withTaskGroup(of: (Int, StreamCandidate?).self) { group in
        for index in start..<min(start + 2, streams.count) {
          group.addTask {
            var candidate = streams[index]
            guard candidate.url.scheme?.lowercased() == "https",
                  let probe = await probePlayback(url: candidate.url, headers: candidate.headers,
                                                   timeout: candidate.kind == .mp4 ? 18 : 10)
            else { return (index, nil) }
            candidate.quality = "\(probe.height)p"
            if probe.hls { candidate.kind = .hls }
            return (index, candidate)
          }
        }
        var checks: [(Int, StreamCandidate?)] = []
        for await result in group { checks.append(result) }
        verified += checks.sorted { $0.0 < $1.0 }.compactMap { $0.1 }
      }
    }
    return verified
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

  // MARK: - Playback probe

  /// Wait for AVPlayerItem readyToPlay / failed (immediate-ish). Timeout → treat as failure.
  private static func probePlayback(url: URL, headers: [String: String], timeout: TimeInterval = 10) async -> (height: Int, hls: Bool)? {
    await withCheckedContinuation { continuation in
      let resume = ResumeOnceBox()
      DispatchQueue.main.async {
        let opts: [String: Any] = ["AVURLAssetHTTPHeaderFieldsKey": headers]
        let asset = AVURLAsset(url: url, options: opts)
        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)

        var observer: NSKeyValueObservation?
        let finish: @MainActor @Sendable ((Int, Bool)?) -> Void = { result in
          resume.resume {
            observer?.invalidate()
            observer = nil
            player.replaceCurrentItem(with: nil)
            continuation.resume(returning: result)
          }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
          finish(nil)
        }

        observer = item.observe(\.status, options: [.initial, .new]) { item, _ in
          switch item.status {
          case .readyToPlay:
            Task { @MainActor in
              // HLS can expose variants before its video tracks materialize.
              let variants = (try? await asset.load(.variants)) ?? []
              var height = variants.compactMap { $0.videoAttributes?.presentationSize.height }.max() ?? 0
              if height == 0 { height = item.presentationSize.height }
              if height == 0, let track = try? await asset.loadTracks(withMediaType: .video).first {
                height = (try? await track.load(.naturalSize))?.height ?? 0
              }
              finish(height.isFinite && height > 0 && height < 65536 ? (Int(height), !variants.isEmpty) : nil)
            }
          case .failed:
            Task { @MainActor in finish(nil) }
          case .unknown:
            break
          @unknown default:
            break
          }
        }
      }
    }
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

private final class ResumeOnceBox: @unchecked Sendable {
  private let lock = NSLock()
  private var didResume = false

  func resume(_ block: () -> Void) {
    lock.lock()
    guard !didResume else {
      lock.unlock()
      return
    }
    didResume = true
    lock.unlock()
    block()
  }
}
