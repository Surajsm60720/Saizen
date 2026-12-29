import Foundation

struct PlaybackNetworkPolicy {
  enum Mode: String, CaseIterable {
    case auto = "Auto"
    case low = "Low data"
    case best = "Best quality"
  }

  static func recoveryDelay(observed: Double) -> Int {
    observed.isFinite && observed > 0 && observed < 300_000 ? 6 : 9
  }

  private var ceiling = 500_000.0
  private var stableSamples = 0

  mutating func limit(mode: Mode, observed: Double, buffer: Double, playing: Bool) -> Double {
    if mode == .best { return 0 }
    // Give AVPlayer room to adapt, but avoid a large initial rendition until
    // the player has a sustained lead over the playhead.
    if mode == .auto {
      if playing && buffer >= 12 {
        stableSamples += 1
      } else {
        stableSamples = 0
      }
      if stableSamples >= 3 { return 0 }
      return 200_000
    }
    let maximum = 360_000.0
    guard observed.isFinite, observed > 0 else { return min(ceiling, maximum) }
    let target = max(100_000, min(maximum, observed * 0.75))
    if target < ceiling || (playing && buffer < 2) {
      ceiling = min(target, playing && buffer < 2 ? 200_000 : maximum)
      stableSamples = 0
    } else if playing && buffer >= 6 {
      stableSamples += 1
      if stableSamples >= 3 {
        ceiling = min(target, ceiling * 1.5)
        stableSamples = 0
      }
    } else {
      stableSamples = 0
    }
    return min(ceiling, maximum)
  }
}

extension PlaybackNetworkPolicy {
  // Only self-contained variants can be played without their master playlist.
  static func fallbackVariant(in playlist: String, base: URL) -> URL? {
    guard playlist.hasPrefix("#EXTM3U"),
          !playlist.contains("#EXT-X-MEDIA:"),
          !playlist.contains("#EXT-X-SESSION-KEY:") else { return nil }
    let lines = playlist.split(whereSeparator: \.isNewline)
    var variants: [(Int, URL)] = []
    for (index, line) in lines.enumerated() where line.hasPrefix("#EXT-X-STREAM-INF:") {
      guard index + 1 < lines.count, !lines[index + 1].hasPrefix("#"),
            let range = line.range(of: "BANDWIDTH="),
            let bandwidth = Int(line[range.upperBound...].prefix(while: { $0.isNumber })),
            bandwidth > 0,
            let url = URL(string: String(lines[index + 1]), relativeTo: base)?.absoluteURL,
            url.scheme == base.scheme, url.host == base.host, url.port == base.port,
            url.user == nil, url.password == nil else { return nil }
      variants.append((bandwidth, url))
    }
    guard variants.count > 1 else { return nil }
    return variants.min { $0.0 < $1.0 }?.1
  }
}
