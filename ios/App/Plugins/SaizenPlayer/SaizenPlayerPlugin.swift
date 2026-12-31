import Capacitor
import UIKit

@objc(SaizenPlayerPlugin)
public class SaizenPlayerPlugin: CAPPlugin, CAPBridgedPlugin {
  public let identifier = "SaizenPlayerPlugin"
  public let jsName = "SaizenPlayer"
  public let pluginMethods: [CAPPluginMethod] = {
    var methods: [CAPPluginMethod] = [
      CAPPluginMethod(name: "spawnPlayer", returnType: CAPPluginReturnPromise),
      CAPPluginMethod(name: "playStream", returnType: CAPPluginReturnPromise),
      CAPPluginMethod(name: "stopPlayer", returnType: CAPPluginReturnPromise)
    ]
    #if DEBUG
    methods.append(CAPPluginMethod(name: "runModuleDay0Spike", returnType: CAPPluginReturnPromise))
    #endif
    return methods
  }()

  public override func load() {
    PlaybackProgressReporter.shared.bind(plugin: self)
  }

  /// Only allow remote https media, or an *active* authenticated loopback stream.
  private static func isAllowedPlaybackURL(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased() else { return false }
    if scheme == "https" {
      return url.host != nil && !(url.host?.isEmpty ?? true)
    }
    if scheme == "http" {
      let host = (url.host ?? "").lowercased()
      guard host == "127.0.0.1" || host == "localhost" else { return false }
      // Bind to a live HTTPRangeServer session token (not any loopback path).
      return HTTPRangeServer.isAuthorizedActiveStreamURL(url)
    }
    return false
  }

  private static func parseSkipInterval(_ raw: Any?) -> SkipInterval? {
    guard let dict = raw as? [String: Any] else { return nil }
    func num(_ key: String) -> Double? {
      if let d = dict[key] as? Double { return d }
      if let i = dict[key] as? Int { return Double(i) }
      if let n = dict[key] as? NSNumber { return n.doubleValue }
      if let s = dict[key] as? String { return Double(s) }
      return nil
    }
    guard let start = num("start"), let end = num("end") else { return nil }
    return SkipInterval(start: start, end: end)
  }

  private static func parseHeaders(_ raw: Any?) -> [String: String] {
    guard let dict = raw as? [String: Any] else { return [:] }
    var out: [String: String] = [:]
    for (key, value) in dict {
      if let s = value as? String {
        out[key] = s
      } else if let n = value as? NSNumber {
        out[key] = n.stringValue
      }
    }
    return out
  }

  /// HTTPS-only gate for CDN `playStream` (no loopback).
  private static func isAllowedStreamURL(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https" else { return false }
    guard let host = url.host, !host.isEmpty else { return false }
    return true
  }

  static func parseSessionOptions(_ call: CAPPluginCall) -> PlayerSessionOptions {
    let skip = call.getObject("skipTimes")
    let op = parseSkipInterval(skip?["op"])
    let ed = parseSkipInterval(skip?["ed"])
    let total = call.getInt("totalEpisodes")
    let hasNext =
      call.getBool("hasNextEpisode")
      ?? (total.map { t in
        let ep = call.getInt("episode") ?? 0
        return ep > 0 && ep < t
      } ?? false)

    return PlayerSessionOptions(
      resolution: call.getString("resolution"),
      sourceLabel: call.getString("sourceLabel"),
      totalEpisodes: total,
      hasNextEpisode: hasNext,
      autoSkipOpEd: call.getBool("autoSkipOpEd") ?? false,
      gestureSeekEnabled: call.getBool("gestureSeekEnabled") ?? true,
      doubleTapSeekSec: call.getInt("doubleTapSeekSec") ?? 10,
      tripleTapSeekSec: call.getInt("tripleTapSeekSec") ?? 30,
      autoplayNext: call.getBool("autoplayNext") ?? false,
      resumeSec: call.getDouble("resumeSec") ?? 0,
      lowData: call.getBool("lowData") ?? false,
      bufferAhead: call.getBool("bufferAhead") ?? false,
      isIncognito: call.getBool("isIncognito") ?? false,
      op: op,
      ed: ed
    )
  }

  @objc func spawnPlayer(_ call: CAPPluginCall) {
    guard let urlString = call.getString("url"), let url = URL(string: urlString) else {
      call.reject("Missing or invalid url")
      return
    }
    guard Self.isAllowedPlaybackURL(url) else {
      call.reject("Playback URL not allowed (https or http://127.0.0.1 only)")
      return
    }
    // Omit → preferredHint (https CDN / AVF → avplayer; mkv/etc → vlc).
    let hint: PlayerHint = {
      if let raw = call.getString("playerHint"), let parsed = PlayerHint(rawValue: raw) {
        return parsed
      }
      return PlayerRouter.preferredHint(for: url)
    }()
    let title = call.getString("title")
    let anilistId = call.getInt("anilistId") ?? call.getInt("mediaId") ?? 0
    let episode = call.getInt("episode") ?? 0
    let idMal = call.getInt("idMal")
    let options = Self.parseSessionOptions(call)
    let context = PlaybackContext(
      anilistId: anilistId,
      episode: episode,
      idMal: idMal,
      options: options
    )

    // Capture session now so a later play can't be killed by this player's dismiss.
    let session = SaizenPlayback.currentSessionID
    PlaybackProgressReporter.shared.resetThrottle()

    DispatchQueue.main.async {
      guard let root = self.bridge?.viewController else {
        call.reject("No view controller")
        return
      }
      var presenter = root
      while let presented = presenter.presentedViewController {
        presenter = presented
      }
      PlayerRouter.present(
        from: presenter,
        url: url,
        hint: hint,
        title: title,
        context: context
      ) {
        // Only purge if this is still the same playback session.
        SaizenPlayback.stopAndPurge(expecting: session)
      }
      call.resolve()
    }
  }

  @objc func playStream(_ call: CAPPluginCall) {
    guard let urlString = call.getString("url"), let url = URL(string: urlString) else {
      call.reject("Missing or invalid url")
      return
    }
    guard Self.isAllowedStreamURL(url) else {
      call.reject("playStream requires https URL")
      return
    }
    // Omit → preferredHint (default avplayer for CDN; mkv/etc → vlc).
    let hint: PlayerHint = {
      if let raw = call.getString("playerHint"), let parsed = PlayerHint(rawValue: raw) {
        return parsed
      }
      return PlayerRouter.preferredHint(for: url)
    }()
    let title = call.getString("title")
    let anilistId = call.getInt("anilistId") ?? call.getInt("mediaId") ?? 0
    let episode = call.getInt("episode") ?? 0
    let idMal = call.getInt("idMal")
    let headers = Self.parseHeaders(call.getObject("headers"))
    let options = Self.parseSessionOptions(call)
    let context = PlaybackContext(
      anilistId: anilistId,
      episode: episode,
      idMal: idMal,
      options: options
    )
    let subtitleURL: URL? = {
      guard let raw = call.getString("subtitle"), let u = URL(string: raw),
            u.scheme?.lowercased() == "https" else { return nil }
      return u
    }()

    let session = SaizenPlayback.currentSessionID
    PlaybackProgressReporter.shared.resetThrottle()

    DispatchQueue.main.async {
      SaizenModulesPlugin.stopScan()
      guard let root = self.bridge?.viewController else {
        call.reject("No view controller")
        return
      }
      var presenter = root
      while let presented = presenter.presentedViewController {
        presenter = presented
      }
      PlayerRouter.present(
        from: presenter,
        url: url,
        hint: hint,
        title: title,
        context: context,
        headers: headers,
        subtitleURL: subtitleURL
      ) {
        SaizenPlayback.stopAndPurge(expecting: session)
      }
      call.resolve()
    }
  }

  @objc func stopPlayer(_ call: CAPPluginCall) {
    let session = SaizenPlayback.currentSessionID
    DispatchQueue.main.async {
      self.bridge?.viewController?.dismiss(animated: true) {
        SaizenPlayback.stopAndPurge(expecting: session)
      }
      call.resolve()
    }
  }

  #if DEBUG
  @objc func runModuleDay0Spike(_ call: CAPPluginCall) {
    DispatchQueue.main.async {
      guard let root = self.bridge?.viewController else {
        call.reject("No view controller")
        return
      }

      Task {
        do {
          let result = try await ModuleDay0Spike.run(from: root)
          var payload: [String: Any] = [
            "moduleId": result.moduleId,
            "sourceName": result.sourceName,
            "streamUrl": result.streamURL.absoluteString
          ]
          if let quality = result.quality {
            payload["quality"] = quality
          }
          call.resolve(payload)
        } catch {
          let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
          NSLog("[Saizen] Day0 spike failed: %@", message)
          call.reject(message)
        }
      }
    }
  }
  #endif
}
