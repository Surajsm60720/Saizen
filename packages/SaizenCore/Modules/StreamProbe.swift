import AVFoundation
import Foundation

/// Checks that a stream answers with real video, using a few small requests.
///
/// Opening every stream in a hidden player took up to 18 seconds each. Reading the playlist and the
/// first bytes of video catches the same dead links, login pages and expired addresses.
enum StreamProbe {
  struct Result: Equatable {
    /// Tallest picture on offer. Zero when the stream doesn't say.
    var height = 0
    var hls = false
  }

  struct Playlist: Equatable {
    var height = 0
    /// Variant playlists of a master playlist, or empty.
    var variants: [URL] = []
    var firstSegment: URL?
  }

  static func check(_ stream: StreamCandidate) async -> Result? {
    guard stream.url.scheme?.lowercased() == "https" else { return nil }
    guard let head = try? await read(stream.url, headers: stream.headers, partial: stream.kind == .mp4) else { return nil }
    let label = StreamResolver.parseQuality(stream.quality ?? stream.title)
    guard let text = head.playlist else {
      guard looksLikeVideo(head.data) else { return nil }
      return Result(height: label > 0 ? label : await measure(stream), hls: false)
    }
    guard var list = parse(text, base: head.url) else { return nil }
    let height = list.height
    // Probe the top two variants concurrently so a dead first variant doesn't stall fallback.
    if !list.variants.isEmpty {
      let candidates = Array(list.variants.prefix(2))
      let media: Playlist? = await withTaskGroup(of: (Int, Playlist?).self) { group in
        for (idx, url) in candidates.enumerated() {
          group.addTask {
            guard let next = try? await read(url, headers: stream.headers), let text = next.playlist,
                  let found = parse(text, base: next.url), found.firstSegment != nil else { return (idx, nil) }
            return (idx, found)
          }
        }
        var best: (Int, Playlist)?
        for await (idx, found) in group {
          guard let found else { continue }
          if idx == 0 {
            group.cancelAll()
            return found
          }
          if best == nil || idx < best!.0 { best = (idx, found) }
        }
        return best?.1
      }
      guard let media else { return nil }
      list = media
    }
    guard let segment = list.firstSegment, await !isDead(segment, headers: stream.headers) else { return nil }
    return Result(height: height > 0 ? height : label, hls: true)
  }

  /// Whether the first piece of video is known to be missing. The playlists already answered, so a
  /// slow network gets the benefit of the doubt, and the player moves on if the video never starts.
  private static func isDead(_ segment: URL, headers: [String: String]) async -> Bool {
    await withTaskGroup(of: Bool.self) { group in
      group.addTask {
        guard let bytes = try? await read(segment, headers: headers, partial: true) else { return true }
        return bytes.data.isEmpty || isPage(bytes.data)
      }
      group.addTask { try? await Task.sleep(for: .milliseconds(900)); return false }
      defer { group.cancelAll() }
      return await group.next() ?? false
    }
  }

  // MARK: - Reading

  private struct Answer {
    let data: Data
    let url: URL
    var playlist: String? {
      let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}").union(.whitespacesAndNewlines))
      return text.hasPrefix("#EXTM3U") ? text : nil
    }
  }

  /// Reads a whole playlist, or only the first bytes of anything else.
  private static func read(_ url: URL, headers: [String: String], partial: Bool = false) async throws -> Answer {
    guard url.scheme?.lowercased() == "https" else { throw URLError(.appTransportSecurityRequiresSecureConnection) }
    var request = URLRequest(url: url, timeoutInterval: 6)
    headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
    if partial { request.setValue("bytes=0-1023", forHTTPHeaderField: "Range") }
    let (bytes, response) = try await ModuleFetchSession.connections.bytes(for: request)
    defer { bytes.task.cancel() }
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 || http.statusCode == 206,
          http.url?.scheme?.lowercased() == "https" else { throw URLError(.badServerResponse) }
    var data = Data()
    var limit = 1024
    for try await byte in bytes {
      data.append(byte)
      if data.count == 16, String(decoding: data, as: UTF8.self).contains("#EXTM3U") { limit = 2_000_000 }
      if data.count >= limit { break }
    }
    return Answer(data: data, url: http.url ?? url)
  }

  static func looksLikeVideo(_ data: Data) -> Bool {
    let bytes = [UInt8](data.prefix(16))
    guard bytes.count >= 12, !isPage(data) else { return false }
    let box = String(decoding: bytes[4..<8], as: UTF8.self)
    let mp4 = ["ftyp", "moov", "mdat", "free", "skip", "wide", "styp"].contains(box)
    let matroska = bytes.starts(with: [0x1A, 0x45, 0xDF, 0xA3])
    return mp4 || matroska || bytes[0] == 0x47
  }

  private static func isPage(_ data: Data) -> Bool {
    guard let start = data.firstIndex(where: { !" \n\r\t".utf8.contains($0) }) else { return true }
    guard data[start] == UInt8(ascii: "<") || data[start] == UInt8(ascii: "{") else { return false }
    // Encrypted video can start with any byte, but it doesn't go on as text.
    return data[start...].prefix(8).allSatisfy { (0x20...0x7E).contains($0) || [9, 10, 13].contains($0) }
  }

  static func parse(_ text: String, base: URL) -> Playlist? {
    guard text.hasPrefix("#EXTM3U") else { return nil }
    var list = Playlist()
    var expects = ""
    for raw in text.split(whereSeparator: \.isNewline) {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.hasPrefix("#EXT-X-STREAM-INF") {
        expects = "variant"
        if let match = line.range(of: #"RESOLUTION=\d+x\d+"#, options: .regularExpression),
           let height = Int(line[match].split(separator: "x").last ?? "") {
          list.height = max(list.height, height)
        }
      } else if line.hasPrefix("#EXTINF") {
        expects = "segment"
      } else if !line.isEmpty, !line.hasPrefix("#") {
        guard let url = URL(string: line, relativeTo: base)?.absoluteURL else { continue }
        if expects == "variant" { list.variants.append(url) }
        if expects == "segment" { list.firstSegment = url; break }
        expects = ""
      }
    }
    return list.variants.isEmpty && list.firstSegment == nil ? nil : list
  }

  /// A plain video file with no quality label. Unknown is fine, so give up quickly.
  private static func measure(_ stream: StreamCandidate) async -> Int {
    await withTaskGroup(of: Int.self) { group in
      group.addTask {
        let asset = AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": stream.headers])
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize), size.height.isFinite, size.height > 0 else { return 0 }
        return Int(size.height)
      }
      group.addTask { try? await Task.sleep(for: .milliseconds(1500)); return 0 }
      defer { group.cancelAll() }
      return await group.next() ?? 0
    }
  }
}
