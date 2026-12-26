import AVFoundation
import Foundation

enum DownloadValidation: String {
  case mp4, hls

  enum Failure: LocalizedError {
    case http(Int), incomplete, invalid, offline

    var errorDescription: String? {
      switch self {
      case .http(let code): return "The source returned HTTP \(code). Try another source."
      case .incomplete: return "The video download was incomplete. Try again."
      case .invalid: return "The source didn’t return a playable video."
      case .offline: return "The video isn’t available offline. Try another source."
      }
    }
  }

  // Called on URLSession's serial delegate queue while its temporary file is valid.
  static func inspect(_ file: URL, response: URLResponse?) throws -> Self {
    guard let http = response as? HTTPURLResponse else { throw Failure.invalid }
    guard [200, 206].contains(http.statusCode) else { throw Failure.http(http.statusCode) }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    let size = try handle.seekToEnd()
    guard size > 0 else { throw Failure.incomplete }
    if http.statusCode == 206 {
      // A resumed transfer must have produced the entire file, not just its last range.
      guard let range = http.value(forHTTPHeaderField: "Content-Range"),
            range.lowercased().hasPrefix("bytes "),
            let start = UInt64(range.dropFirst(6).prefix(while: { $0 != "-" })),
            start < size, range.dropFirst(6) == "\(start)-\(size - 1)/\(size)" else { throw Failure.incomplete }
      if http.expectedContentLength >= 0, UInt64(http.expectedContentLength) != size - start {
        throw Failure.incomplete
      }
    } else if http.value(forHTTPHeaderField: "Content-Encoding") == nil,
              http.expectedContentLength >= 0, UInt64(http.expectedContentLength) != size {
      throw Failure.incomplete
    }
    try handle.seek(toOffset: 0)
    let prefix = try handle.read(upToCount: 8192) ?? Data()
    let text = String(decoding: prefix, as: UTF8.self)
      .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}")))
    if text.hasPrefix("#EXTM3U"), text.contains("#EXT-X-") || text.contains("#EXTINF:") {
      return .hls
    }
    guard prefix.count >= 12, prefix[4..<8].elementsEqual("ftyp".utf8) else { throw Failure.invalid }
    // A fast-start file can still have valid metadata when the final media box is cut short.
    var offset: UInt64 = 0
    while offset < size {
      try handle.seek(toOffset: offset)
      guard let bytes = try handle.read(upToCount: 16), bytes.count >= 8 else { throw Failure.incomplete }
      var length = bytes.prefix(4).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
      if length == 0 { break }
      if length == 1 {
        guard bytes.count == 16 else { throw Failure.incomplete }
        length = bytes.suffix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        guard length >= 16 else { throw Failure.invalid }
      }
      guard length >= 8, length <= size - offset else { throw Failure.incomplete }
      offset += length
    }
    // Avoid copying a full episode just to give AVFoundation a recognizable extension.
    let link = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
    do { try FileManager.default.linkItem(at: file, to: link) }
    catch { try FileManager.default.copyItem(at: file, to: link) }
    defer { try? FileManager.default.removeItem(at: link) }
    let asset = AVURLAsset(url: link)
    let duration = asset.duration.seconds
    guard duration.isFinite, duration > 0, asset.isPlayable else { throw Failure.invalid }
    let generator = AVAssetImageGenerator(asset: asset)
    generator.requestedTimeToleranceBefore = CMTime(seconds: 1, preferredTimescale: 600)
    generator.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
    guard (try? generator.copyCGImage(at: CMTime(seconds: max(0, duration - 0.5), preferredTimescale: 600), actualTime: nil)) != nil
    else { throw Failure.invalid }
    return .mp4
  }
}
