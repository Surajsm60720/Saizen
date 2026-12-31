import AVFoundation
import Foundation

struct Title: Decodable {
  struct Names: Decodable { let romaji: String; let english, native: String? }
  let title: Names
  let id, episodes: Int
  let synonyms: [String]
  let format: String
}

@main struct Latency {
  static func seconds(_ start: TimeInterval) -> Double {
    ((ProcessInfo.processInfo.systemUptime - start) * 1000).rounded() / 1000
  }

  @MainActor static func firstFrame(_ source: StreamCandidate) async -> Double? {
    let start = ProcessInfo.processInfo.systemUptime
    let asset = AVURLAsset(url: source.url, options: ["AVURLAssetHTTPHeaderFieldsKey": source.headers])
    let item = AVPlayerItem(asset: asset)
    let output = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
    item.add(output)
    let player = AVPlayer(playerItem: item)
    player.isMuted = true
    defer { player.pause(); player.replaceCurrentItem(with: nil) }
    player.play()
    while seconds(start) < 15 && item.status != .failed {
      if output.hasNewPixelBuffer(forItemTime: item.currentTime()) { return seconds(start) }
      try? await Task.sleep(for: .milliseconds(40))
    }
    return nil
  }

  @MainActor static func main() async throws {
    let args = CommandLine.arguments
    let titles = try JSONDecoder().decode([Title].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
    let entries = ModuleLibraryClient.backupEntries
    for entry in entries { try await ModuleStore.shared.install(from: entry) }
    let rounds = max(1, Int(args[2]) ?? 1)
    for round in 1...rounds {
      for title in titles {
        let names = [title.title.english].compactMap { $0 } + title.synonyms.prefix(2) + [title.title.native].compactMap { $0 }
        // Seconds someone reads the title page first. Unset, the scan starts cold.
        if let head = ProcessInfo.processInfo.environment["SAIZEN_HEAD_START"].flatMap(Double.init) {
          Task { await StreamResolver.shared.prepare(
            title: title.title.english ?? title.title.romaji, anilistId: title.id, query: title.title.romaji,
            aliases: names, expectedEpisodes: title.episodes, format: title.format) }
          try await Task.sleep(for: .seconds(head))
        }
        let start = ProcessInfo.processInfo.systemUptime
        var ready: [String: Double] = [:]
        var first: StreamCandidate?
        func record(_ found: [StreamCandidate]) {
          first = first ?? found.first
          for source in found where ready[source.moduleId] == nil { ready[source.moduleId] = seconds(start) }
        }
        let results = try await StreamResolver.shared.resolve(
          title: title.title.english ?? title.title.romaji, anilistId: title.id, episode: 1,
          query: title.title.romaji,
          aliases: names,
          expectedEpisodes: title.episodes, format: title.format, onReady: record)
        record(results)
        let all = seconds(start)
        var row: [String: Any] = ["round": round, "title": title.title.romaji, "ready": ready, "all": all]
        row["status"] = Dictionary(uniqueKeysWithValues: entries.map { entry in
          (entry.id, ModuleHealth.shared.snapshot(entry.id)?["last"] as? String ?? "unknown")
        })
        if let first {
          row["first"] = first.moduleId
          row["frame"] = await firstFrame(first)
        }
        var routes: [String: String] = [:]
        for stream in results where routes[stream.moduleId] == nil {
          routes[stream.moduleId] = stream.kind.rawValue
        }
        row["routes"] = routes
        let data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        fflush(stdout)
      }
    }
  }
}
