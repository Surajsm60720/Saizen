import Foundation

struct ShowLookup: Sendable {
  let titles: [String]
  let expected: Int?
  let format: String
  let mediaID: Int

  init(_ title: String, query: String?, aliases: [String], expected: Int?, format: String?, id: Int) {
    var seen = Set<String>()
    var names = [query ?? "", title] + aliases.prefix(8)
    // Some indexes omit a subtitle that AniList also lists separately.
    if let query, let separator = query.range(of: ": "),
       aliases.contains(where: { Self.key($0) == Self.key(String(query[separator.upperBound...])) }),
       format == "TV", !query.lowercased().contains("season") {
      names.insert(String(query[..<separator.lowerBound]), at: 2)
    }
    titles = names.compactMap {
      let value = $0.trimmingCharacters(in: .whitespacesAndNewlines)
      let key = Self.key(value)
      return !key.isEmpty && seen.insert(key).inserted ? value : nil
    }
    self.expected = expected
    self.format = format ?? ""
    mediaID = id
  }

  private static func key(_ raw: String) -> String {
    raw.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
      .lowercased()
      .replacingOccurrences(of: #"(?:\s+|[\[(])(?:subbed|dubbed|sub|dub|bd|blu-ray)[\])]?$"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"\b(\d+)(?:st|nd|rd|th) season\b"#, with: "season $1", options: .regularExpression)
      .replacingOccurrences(of: #"\bs0*(\d+)\b"#, with: "season $1", options: .regularExpression)
      .components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
  }

  var cacheKey: String { "\(mediaID)|\(format)|" + titles.joined(separator: "|") }

  func bestURL(_ rows: [[String: Any]]) -> String? {
    let keys = titles.map(Self.key)
    var best: (Int, String)?
    for row in rows {
      guard let url = (row["url"] ?? row["href"]) as? String, !url.isEmpty,
            let title = (row["title"] ?? row["name"]) as? String else { continue }
      let explicitID = row["anilistId"].flatMap { Int(String(describing: $0)) }
      if mediaID > 0, let id = explicitID, id > 0, id != mediaID { continue }
      if let kind = (row["format"] as? String)?.uppercased(),
         ["TV","MOVIE","OVA","SPECIAL","ONA"].contains(kind), !format.isEmpty, kind != format { continue }
      // AnimeUnity localizes names, but retains the AniList cover identifier.
      if mediaID > 0 {
        if explicitID == mediaID { return url }
        if let raw = row["image"] as? String, let image = URL(string: raw),
           image.host == "img.animeunity.cv", image.path.hasPrefix("/anime/"),
           URL(string: url)?.host == "animeunity.cv",
           image.lastPathComponent.range(of: "^[bnx]{0,2}\(mediaID)[.-]", options: .regularExpression) != nil {
          return url
        }
      }
      let key = Self.key(title)
      guard let rank = keys.firstIndex(of: key) else { continue }
      if rank < (best?.0 ?? Int.max) { best = (rank, url) }
    }
    return best?.1
  }

  func incomplete(_ rows: [[String: Any]]) -> Bool {
    guard let expected, expected > 0 else { return false }
    let numbers = Set(rows.compactMap { row -> Int? in
      guard let raw = row["number"] ?? row["episode"] ?? row["ep"] else { return nil }
      return Int(String(describing: raw))
    })
    return numbers.isEmpty ? rows.count < expected : numbers.filter { $0 > 0 && $0 <= expected }.count < expected
  }
}

// Store only aggregate outcomes on this device. No URLs, queries or title identifiers.
final class ModuleHealth: @unchecked Sendable {
  static let shared = ModuleHealth()
  private let defaults: UserDefaults
  private let lock = NSLock()
  private let key = "saizen.modules.recentChecks"
  init(defaults: UserDefaults = .standard) { self.defaults = defaults }

  struct Check: Codable {
    let outcome: String
    let incomplete: Bool
    let height: Int
  }

  private func history(_ id: String) -> [Check] {
    guard let data = defaults.data(forKey: key + "." + id) else { return [] }
    return (try? JSONDecoder().decode([Check].self, from: data)) ?? []
  }

  func clear(_ id: String) {
    lock.lock()
    defer { lock.unlock() }
    defaults.removeObject(forKey: key + "." + id)
  }

  func record(_ id: String, _ outcome: String, incomplete: Bool = false, height: Int = 0) {
    lock.lock()
    defer { lock.unlock() }
    let recent = history(id).suffix(19) + [Check(outcome: outcome, incomplete: incomplete, height: height)]
    defaults.set(try? JSONEncoder().encode(Array(recent)), forKey: key + "." + id)
  }

  func snapshot(_ id: String) -> [String: Any]? {
    lock.lock()
    defer { lock.unlock() }
    let checks = history(id)
    guard let last = checks.last else { return nil }
    return ["attempts": checks.count, "successes": checks.filter { $0.outcome == "ready" }.count,
            "last": last.outcome, "incomplete": last.incomplete, "height": last.height]
  }

  func score(_ id: String) -> Double {
    lock.lock()
    defer { lock.unlock() }
    let checks = history(id)
    let wins = checks.reduce(0.0) { $0 + ($1.outcome == "ready" ? ($1.incomplete ? 0.8 : 1) : 0) }
    return (wins + 2) / Double(checks.count + 4)
  }
}
