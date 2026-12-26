import AVFoundation
import Foundation

@main struct Transfers {
  static func main() async throws {
    let args = CommandLine.arguments
    let source = try Data(contentsOf: URL(fileURLWithPath: args[1]))
    let base = URL(string: "http://127.0.0.1:" + args[2])!
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    func attempt(_ name: String, _ number: Int = 1) async -> String {
      var request = URLRequest(url: base.appendingPathComponent(name))
      request.setValue(String(number), forHTTPHeaderField: "X-Attempt")
      request.setValue("https://example.org/", forHTTPHeaderField: "Referer")
      do {
        let (temp, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: temp) }
        let route: DownloadValidation
        do { route = try DownloadValidation.inspect(temp, response: response) }
        catch { return "reject" }
        if route == .hls { return "hls" }
        let saved = root.appendingPathComponent(UUID().uuidString + ".mp4")
        try FileManager.default.moveItem(at: temp, to: saved)
        defer { try? FileManager.default.removeItem(at: saved) }
        guard try Data(contentsOf: saved) == source else { return "corrupt" }
        let player = AVURLAsset(url: saved)
        let duration = try await player.load(.duration).seconds
        guard duration > 0, !(try await player.loadTracks(withMediaType: .audio)).isEmpty else { return "invalid" }
        let frames = AVAssetImageGenerator(asset: player)
        for fraction in [0.0, 0.5, 0.95] {
          _ = try await frames.image(at: CMTime(seconds: duration * fraction, preferredTimescale: 600))
        }
        return "offline"
      } catch { return Task.isCancelled ? "cancelled" : "transport" }
    }

    var failures = 0
    func check(_ name: String, _ result: String, _ expected: String) {
      if result != expected { failures += 1 }
      print(name, result, result == expected ? "PASS" : "FAIL expected " + expected)
    }
    for name in Array(repeating: "video", count: 10) + ["binary", "header"] {
      check(name, await attempt(name), "offline")
    }
    for name in ["signed", "disguised", "redirect"] { check(name, await attempt(name), "hls") }
    for name in ["empty", "html", "missing", "expired", "truncated", "tail"] {
      check(name, await attempt(name), "reject")
    }
    check("retry-1", await attempt("retry"), "reject")
    check("retry-2", await attempt("retry", 2), "offline")
    let slow = Task { await attempt("slow") }
    try await Task.sleep(for: .milliseconds(60))
    slow.cancel()
    check("cancel", await slow.value, "cancelled")
    async let good = attempt("video")
    async let bad = attempt("expired")
    async let list = attempt("signed")
    check("concurrent-video", await good, "offline")
    check("concurrent-error", await bad, "reject")
    check("concurrent-playlist", await list, "hls")
    if failures != 0 { exit(1) }
  }
}
