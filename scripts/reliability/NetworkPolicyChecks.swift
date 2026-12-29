import Foundation

@main struct NetworkPolicyChecks {
  static func main() {
    precondition(PlaybackNetworkPolicy.recoveryDelay(observed: 205_000) == 6)
    precondition(PlaybackNetworkPolicy.recoveryDelay(observed: 420_000) == 9)
    precondition(PlaybackNetworkPolicy.recoveryDelay(observed: 0) == 9)
    var policy = PlaybackNetworkPolicy()
    let initial = policy.limit(mode: .auto, observed: 0, buffer: 0, playing: false)
    precondition(initial == 200_000)
    for _ in 0..<2 {
      precondition(policy.limit(mode: .auto, observed: 420_000, buffer: 12, playing: true) == initial)
    }
    precondition(policy.limit(mode: .auto, observed: 420_000, buffer: 12, playing: true) == 0)
    precondition(policy.limit(mode: .auto, observed: 420_000, buffer: 1, playing: true) == initial)
    let reduced = policy.limit(mode: .low, observed: 256_000, buffer: 1, playing: true)
    precondition(reduced <= 200_000)
    for _ in 0..<2 {
      precondition(policy.limit(mode: .low, observed: 1_000_000, buffer: 10, playing: true) == reduced)
    }
    precondition(policy.limit(mode: .low, observed: 1_000_000, buffer: 10, playing: true) > reduced)
    precondition(policy.limit(mode: .low, observed: 1_000_000, buffer: 12, playing: true) <= 360_000)
    precondition(policy.limit(mode: .best, observed: 256_000, buffer: 1, playing: true) == 0)

    let master = """
    #EXTM3U
    #EXT-X-STREAM-INF:BANDWIDTH=700000
    high.m3u8
    #EXT-X-STREAM-INF:BANDWIDTH=140000
    low.m3u8
    """
    let base = URL(string: "https://example.org/show/master.m3u8")!
    let fallback = PlaybackNetworkPolicy.fallbackVariant(in: master, base: base)
    precondition(fallback?.absoluteString == "https://example.org/show/low.m3u8")
    precondition(PlaybackNetworkPolicy.fallbackVariant(in: master + "\n#EXT-X-MEDIA:TYPE=AUDIO", base: base) == nil)
    let other = master.replacingOccurrences(of: "low.m3u8", with: "https://other.example/low.m3u8")
    precondition(PlaybackNetworkPolicy.fallbackVariant(in: other, base: base) == nil)
    print("Network policy checks passed")
  }
}
