import Foundation

public enum ModuleLibraryClient {
  /// The community library. The earlier host (library.cufiy.net) shut down in 2026.
  public static let catalogURL = URL(string: "https://raw.githubusercontent.com/xdfkenny/xdfkenny-Modules/main/modules.json")!

  private static let extraCatalogsKey = "saizen.modules.extraCatalogUrls"
  static let publicCatalog = URL(string: "https://saizen.vercel.app/modules/index.json")!
  private static let legacyRoot = "https://raw.githubusercontent.com/Surajsm60720/saizen-modules/main/"

  // Upgrade saved v1.5.2 URLs without redirecting unrelated custom modules.
  static func publicURL(for url: URL) -> URL {
    let file = url.lastPathComponent
    guard ["index.json", "hstream.js", "haho.js", "hentaimama.js", "hentaihaven.js"].contains(file),
          url.absoluteString == legacyRoot + file else { return url }
    return publicCatalog.deletingLastPathComponent().appendingPathComponent(file)
  }

  static func data(for url: URL, timeout: TimeInterval = 60) async throws -> Data {
    guard url.scheme?.lowercased() == "https" else { throw ModuleFetchError.nonHttps }
    let request = URLRequest(url: publicURL(for: url), timeoutInterval: timeout)
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw ModuleFetchError.badResponse }
    guard (200..<300).contains(http.statusCode) else {
      throw ModuleStoreError.downloadFailed(http.statusCode)
    }
    return data
  }

  /// User-added HTTPS catalog index URLs (e.g. personal NSFW `index.json`).
  public static func extraCatalogURLs() -> [URL] {
    let raw = UserDefaults.standard.stringArray(forKey: extraCatalogsKey) ?? []
    let urls = raw.compactMap { URL(string: $0) }.filter { $0.scheme?.lowercased() == "https" }
    var seen = Set<URL>()
    let migrated = urls.map(publicURL).filter { seen.insert($0).inserted }
    if migrated != urls { setExtraCatalogURLs(migrated) }
    return migrated
  }

  public static func setExtraCatalogURLs(_ urls: [URL]) {
    let https = urls
      .map(publicURL)
      .filter { $0.scheme?.lowercased() == "https" }
      .map(\.absoluteString)
    // Dedupe preserving order
    var seen = Set<String>()
    var out: [String] = []
    for u in https {
      if seen.insert(u).inserted { out.append(u) }
    }
    UserDefaults.standard.set(out, forKey: extraCatalogsKey)
  }

  @discardableResult
  public static func addExtraCatalogURL(_ url: URL) throws -> [URL] {
    guard url.scheme?.lowercased() == "https" else {
      throw ModuleStoreError.nonHttps(url.absoluteString)
    }
    let url = publicURL(for: url)
    var urls = extraCatalogURLs()
    if !urls.contains(where: { $0.absoluteString == url.absoluteString }) {
      urls.append(url)
      setExtraCatalogURLs(urls)
    }
    return extraCatalogURLs()
  }

  @discardableResult
  public static func removeExtraCatalogURL(_ url: URL) -> [URL] {
    let next = extraCatalogURLs().filter { $0 != publicURL(for: url) }
    setExtraCatalogURLs(next)
    return next
  }

  // Metadata only. The user still explicitly installs each pinned script.
  static let backupEntries: [ModuleCatalogEntry] = {
    let root = "https://raw.githubusercontent.com/xdfkenny/Sora-Modules/73f865c537ce23fdfd723a60c780ed64f3fca687"
    return [
      ("animegg", "AnimeGG", "https://www.animegg.org/", "MP4"),
      ("animeunity", "AnimeUnity (Italian)", "https://animeunity.cv/", "HLS")
    ].map { slug, name, base, kind in
      let directory = slug == "animeunity" ? "AnimeUnity" : slug
      return ModuleCatalogEntry(id: "backup-\(slug)", sourceName: name,
        scriptUrl: "\(root)/\(directory)/\(slug).js", baseUrl: base,
        streamType: kind, status: "active", type: "anime", nsfw: false)
    }
  }()

  static func merge(_ catalogs: [[ModuleCatalogEntry]], backups: Bool = true) -> [ModuleCatalogEntry] {
    var seen = Set<String>()
    var merged = catalogs.flatMap { $0 }.filter { seen.insert($0.id).inserted }
    for entry in backupEntries where backups && !merged.contains(where: {
      $0.id == entry.id || $0.sourceName.lowercased() == entry.sourceName.lowercased()
    }) {
      merged.append(entry)
    }
    return merged
  }

  public static func fetchCatalog() async throws -> [ModuleCatalogEntry] {
    await loadCatalogs().entries
  }

  /// Every catalog at once, plus the ones that could not be read. A saved copy stands in for a
  /// catalog that is out of reach.
  static func loadCatalogs() async -> (entries: [ModuleCatalogEntry], unavailable: [URL]) {
    let urls = [catalogURL] + extraCatalogURLs()
    var catalogs = [[ModuleCatalogEntry]?](repeating: nil, count: urls.count)
    await withTaskGroup(of: (Int, [ModuleCatalogEntry]?).self) { group in
      for (index, url) in urls.enumerated() {
        group.addTask { (index, try? await fetchCatalog(from: url)) }
      }
      for await (index, entries) in group { catalogs[index] = entries }
    }
    let unavailable = urls.indices.filter { catalogs[$0] == nil }.map { urls[$0] }
    if catalogs[0] == nil { catalogs[0] = savedLibrary() }
    // The pinned sources only stand in for a library that has never loaded.
    return (merge(catalogs.compactMap { $0 }, backups: catalogs[0] == nil), unavailable)
  }

  static func importCatalog(from url: URL) async throws -> (urls: [URL], entries: [ModuleCatalogEntry]) {
    let entries = try await fetchCatalog(from: url)
    guard !entries.isEmpty else { throw ModuleFetchError.badResponse }
    return (try addExtraCatalogURL(url), entries)
  }

  public static func fetchCatalog(from url: URL) async throws -> [ModuleCatalogEntry] {
    if url == catalogURL { return try await fetchLibrary() }
    let data = try await data(for: url, timeout: 8)
    return try JSONDecoder().decode([ModuleCatalogEntry].self, from: data)
  }

  public static func pickDay0Candidates(_ entries: [ModuleCatalogEntry]) -> [ModuleCatalogEntry] {
    entries.filter {
      ($0.status ?? "").lowercased() == "active"
        && ($0.type ?? "").lowercased() == "anime"
        && ($0.streamType ?? "").uppercased().contains("HLS")
        && $0.scriptUrl.lowercased().hasPrefix("https://")
        && !$0.isNsfw
    }
  }

  // MARK: - Community library

  private struct Registry: Decodable {
    struct Item: Decodable { let id, name, category: String }
    let modules: [Item]
  }

  private struct Manifests: Decodable {
    struct Item: Decodable {
      let sourceName, type, streamType, language, quality, baseUrl, scriptUrl: String?
      let asyncJS: Bool?
    }
    let modules: [String: Item]
  }

  private struct Checks: Decodable {
    struct Item: Decodable { let status: String? }
    let modules: [String: Item]
  }

  private static func fetchLibrary() async throws -> [ModuleCatalogEntry] {
    let root = catalogURL.deletingLastPathComponent()
    async let registry = data(for: catalogURL, timeout: 12)
    async let manifests = data(for: root.appendingPathComponent("manifest-index.json"), timeout: 12)
    async let checks = data(for: root.appendingPathComponent("module-status.json"), timeout: 12)
    // The daily checks only label sources, so the list still loads without them.
    let entries = try libraryEntries(registry: await registry, manifests: await manifests,
                                     checks: (try? await checks) ?? Data())
    if let data = try? JSONEncoder().encode(entries) { try? data.write(to: libraryCache, options: .atomic) }
    return entries
  }

  /// Direct-video anime sources this app can run, best-checked first.
  static func libraryEntries(registry: Data, manifests: Data, checks: Data) throws -> [ModuleCatalogEntry] {
    let decoder = JSONDecoder()
    let details = try decoder.decode(Manifests.self, from: manifests).modules
    let status = (try? decoder.decode(Checks.self, from: checks).modules) ?? [:]
    let entries = try decoder.decode(Registry.self, from: registry).modules.compactMap { item -> ModuleCatalogEntry? in
      guard let detail = details[item.id], detail.asyncJS == true, let script = detail.scriptUrl,
            let url = URL(string: script), url.scheme?.lowercased() == "https", url.host != nil,
            // Rebuilds for one other app repeat a source that is already listed.
            !item.id.hasSuffix("-shirox") else { return nil }
      let kinds = (item.category + "/" + (detail.type ?? "")).lowercased()
      let stream = detail.streamType ?? ""
      let labels = [item.id, item.name, detail.sourceName ?? "", kinds, stream].joined(separator: " ").lowercased()
      guard kinds.contains("anime"), !labels.contains("torrent") else { return nil }
      // The library lists no adult sources today. One added later belongs in Adult, not here.
      let nsfw = ["hentai", "adult", "nsfw", "porn", "18+"].contains { labels.contains($0) }
      let health = status[item.id]?.status
      guard health != "broken" else { return nil }
      // Keep the identifier people already have installed for the original sources.
      let known = backupEntries.first { $0.id == "backup-" + item.id.lowercased() }
      return ModuleCatalogEntry(
        id: known?.id ?? item.id, sourceName: known?.sourceName ?? detail.sourceName ?? item.name, scriptUrl: script,
        baseUrl: detail.baseUrl, streamType: stream.uppercased(), status: "active", type: "anime",
        quality: detail.quality, nsfw: nsfw, language: detail.language,
        health: health == "working" ? "working" : "unchecked")
    }
    return entries.filter { $0.health == "working" } + entries.filter { $0.health != "working" }
  }

  private static var libraryCache: URL {
    FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
      .appendingPathComponent("saizen-module-library.json")
  }

  private static func savedLibrary() -> [ModuleCatalogEntry]? {
    guard let data = try? Data(contentsOf: libraryCache) else { return nil }
    return try? JSONDecoder().decode([ModuleCatalogEntry].self, from: data)
  }
}
