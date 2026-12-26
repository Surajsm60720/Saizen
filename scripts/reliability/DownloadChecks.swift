import Foundation
import AVFoundation

@main struct DownloadChecks {
  static func main() throws {
    let source = URL(fileURLWithPath: CommandLine.arguments[1])
    let movie = try Data(contentsOf: source)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let playlist = Data("#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=800000\nindex.m3u8\n".utf8)
    let cases: [(String, Int, String, Data, String)] = [
      ("extensionless", 200, "application/octet-stream", playlist, "hls"),
      ("hls", 200, "application/vnd.apple.mpegurl", playlist, "hls"),
      ("mp4", 200, "video/mp4", movie, "mp4"),
      ("binary", 200, "application/octet-stream", movie, "mp4"),
      ("empty", 200, "video/mp4", Data(), "reject"),
      ("html", 200, "text/html", Data("<html>Sign in</html>".utf8), "reject"),
      ("missing", 404, "video/mp4", movie, "reject"),
      ("error", 503, "application/vnd.apple.mpegurl", playlist, "reject"),
      ("truncated", 200, "video/mp4", movie.prefix(512), "reject"),
      ("resumed", 206, "video/mp4", movie, "mp4"),
      ("bad range", 206, "video/mp4", movie, "reject"),
      ("wrong length", 200, "video/mp4", movie, "reject"),
      ("partial", 206, "video/mp4", movie, "reject"),
      ("fake playlist", 200, "application/vnd.apple.mpegurl", Data("<html/>".utf8), "reject"),
      ("fake video", 200, "video/mp4", Data(repeating: 5, count: 4096), "reject")
    ]
    var failures = 0
    for (name, status, mime, body, expected) in cases {
      let temp = root.appendingPathComponent("download.tmp")
      try body.write(to: temp)
      var headers = ["Content-Type": mime, "Content-Length": String(body.count)]
      if name == "wrong length" { headers["Content-Length"] = String(body.count + 1) }
      if name == "resumed" || name == "bad range" {
        headers["Content-Length"] = String(body.count - 100)
        let start = name == "resumed" ? 100 : body.count + 1
        headers["Content-Range"] = "bytes \(start)-\(body.count - 1)/\(body.count)"
      }
      let response = HTTPURLResponse(url: URL(string: "https://example.org/file")!, statusCode: status,
        httpVersion: nil, headerFields: headers)!
      let result = (try? DownloadValidation.inspect(temp, response: response))?.rawValue ?? "reject"
      if result != expected { failures += 1; print("FAIL", name, result, "expected", expected) }
    }
    print("Download checks: \(cases.count - failures)/\(cases.count)")
    if failures > 0 { exit(1) }
  }
}
