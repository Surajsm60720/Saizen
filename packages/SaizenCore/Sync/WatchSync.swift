import Foundation

/// One checkpoint per title. Keep deletion markers so an older device cannot
/// restore an entry that was removed from Continue Watching.
struct WatchPoint: Codable, Equatable {
  let anilistId: Int
  let episode: Int
  let positionSec: Double
  let durationSec: Double
  let completed: Bool
  let updatedAt: Int64
  let totalEpisodes: Int?
  let idMal: Int?
  let title: String?
  let cover: String?
  let deleted: Bool?

  var valid: Bool {
    anilistId > 0 && anilistId <= Int32.max && (1...100_000).contains(episode)
      && positionSec.isFinite && durationSec.isFinite && positionSec >= 0
      && durationSec >= positionSec && durationSec <= 86400
      && updatedAt > 0 && updatedAt < 10_000_000_000_000
      && (totalEpisodes.map { (1...100_000).contains($0) } ?? true)
      && (idMal.map { $0 > 0 && $0 <= Int32.max } ?? true)
      && (title?.count ?? 0) <= 500
      && (cover.map { URL(string: $0)?.scheme == "https" && $0.count <= 2048 } ?? true)
  }

  static var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}

struct WatchSync {
  private struct Document: Codable {
    let version: Int
    let entries: [WatchPoint]
  }

  private static let key = "saizen.sync.folder"
  static var connected: Bool { UserDefaults.standard.data(forKey: key) != nil }

  static func connect(_ folder: URL) throws {
    guard folder.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
    defer { folder.stopAccessingSecurityScopedResource() }
    #if os(macOS)
    let options: URL.BookmarkCreationOptions = .withSecurityScope
    #else
    let options: URL.BookmarkCreationOptions = .minimalBookmark
    #endif
    let data = try folder.bookmarkData(options: options, includingResourceValuesForKeys: nil, relativeTo: nil)
    UserDefaults.standard.set(data, forKey: key)
  }

  static func disconnect() {
    UserDefaults.standard.removeObject(forKey: key)
  }

  static func exchange(_ local: [WatchPoint]) throws -> [WatchPoint] {
    guard let bookmark = UserDefaults.standard.data(forKey: key) else { throw CocoaError(.fileNoSuchFile) }
    #if os(macOS)
    let options: URL.BookmarkResolutionOptions = [.withSecurityScope, .withoutUI]
    #else
    let options: URL.BookmarkResolutionOptions = []
    #endif
    var stale = false
    let folder = try URL(resolvingBookmarkData: bookmark, options: options, relativeTo: nil, bookmarkDataIsStale: &stale)
    guard folder.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
    defer { folder.stopAccessingSecurityScopedResource() }
    if stale { try connect(folder) }
    let file = folder.appendingPathComponent("Saizen-watch-history.json")
    var coordinationError: NSError?
    var result: Result<[WatchPoint], Error>?
    NSFileCoordinator().coordinate(writingItemAt: file, options: .forMerging, error: &coordinationError) { url in
      result = Result { try merge(local, file: url) }
    }
    if let coordinationError { throw coordinationError }
    guard let result else { throw CocoaError(.fileWriteUnknown) }
    return try result.get()
  }

  static func merge(_ local: [WatchPoint], file: URL) throws -> [WatchPoint] {
    var remote: [WatchPoint] = []
    if FileManager.default.fileExists(atPath: file.path) {
      let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
      guard values.isRegularFile == true, values.isSymbolicLink != true,
            let size = values.fileSize, size <= 2_000_000 else { throw CocoaError(.fileReadCorruptFile) }
      let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: file))
      guard document.version == 1 else { throw CocoaError(.fileReadUnknown) }
      remote = document.entries
    }
    var merged: [Int: WatchPoint] = [:]
    for point in remote + local {
      guard point.valid else { throw CocoaError(.fileReadCorruptFile) }
      if let previous = merged[point.anilistId] {
        if previous.updatedAt > point.updatedAt { continue }
        if previous.updatedAt == point.updatedAt {
          if previous.deleted == true || (point.deleted != true && previous.completed) { continue }
          if point.deleted != true && !point.completed { continue }
        }
      }
      merged[point.anilistId] = point
    }
    let ordered = merged.values.sorted { $0.anilistId < $1.anilistId }
    if ordered != remote {
      let data = try JSONEncoder().encode(Document(version: 1, entries: ordered))
      guard data.count <= 2_000_000 else { throw CocoaError(.fileWriteOutOfSpace) }
      try data.write(to: file, options: .atomic)
    }
    return ordered
  }
}
