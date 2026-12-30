import Foundation

public enum ModuleLibraryClient {
  public static let catalogURL = URL(string: "https://library.cufiy.net/api/modules.json")!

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
      ("anizone", "AniZone", "https://anizone.to/", "HLS"),
      ("animeunity", "AnimeUnity (Italian)", "https://animeunity.cv/", "HLS")
    ].map { slug, name, base, kind in
      let directory = slug == "animeunity" ? "AnimeUnity" : slug
      return ModuleCatalogEntry(id: "backup-\(slug)", sourceName: name,
        scriptUrl: "\(root)/\(directory)/\(slug).js", baseUrl: base,
        streamType: kind, status: "active", type: "anime", nsfw: false)
    }
  }()

  static func merge(_ catalogs: [[ModuleCatalogEntry]]) -> [ModuleCatalogEntry] {
    var seen = Set<String>()
    var merged = catalogs.flatMap { $0 }.filter { seen.insert($0.id).inserted }
    for entry in backupEntries where !merged.contains(where: {
      $0.id == entry.id || $0.sourceName.lowercased() == entry.sourceName.lowercased()
    }) {
      merged.append(entry)
    }
    return merged
  }

  public static func fetchCatalog() async throws -> [ModuleCatalogEntry] {
    let urls = [catalogURL] + extraCatalogURLs()
    var catalogs = Array(repeating: [ModuleCatalogEntry](), count: urls.count)
    await withTaskGroup(of: (Int, [ModuleCatalogEntry]).self) { group in
      for (index, url) in urls.enumerated() {
        group.addTask { (index, (try? await fetchCatalog(from: url)) ?? []) }
      }
      for await (index, entries) in group { catalogs[index] = entries }
    }
    return merge(catalogs)
  }

  static func importCatalog(from url: URL) async throws -> (urls: [URL], entries: [ModuleCatalogEntry]) {
    let entries = try await fetchCatalog(from: url)
    guard !entries.isEmpty else { throw ModuleFetchError.badResponse }
    return (try addExtraCatalogURL(url), entries)
  }

  public static func fetchCatalog(from url: URL) async throws -> [ModuleCatalogEntry] {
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
}
