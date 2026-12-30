import Foundation

public enum ModuleLibraryClient {
  public static let catalogURL = URL(string: "https://library.cufiy.net/api/modules.json")!

  private static let extraCatalogsKey = "saizen.modules.extraCatalogUrls"
  static let privateCatalog = URL(string: "https://raw.githubusercontent.com/Surajsm60720/saizen-modules/main/index.json")!
  static let privateCatalogAccount = "saizen-modules.contents"

  // Only the five known files can use this credential. Catalog entries and
  // module scripts cannot choose the destination of an authenticated request.
  static func privateEndpoint(for url: URL) -> URL? {
    let file = url.lastPathComponent
    guard ["index.json", "hstream.js", "haho.js", "hentaimama.js", "hentaihaven.js"].contains(file),
          url == privateCatalog.deletingLastPathComponent().appendingPathComponent(file) else { return nil }
    return URL(string: "https://api.github.com/repos/Surajsm60720/saizen-modules/contents/\(file)?ref=main")
  }

  private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
      completionHandler(nil)
    }
  }

  static func data(for url: URL, token: String? = nil, timeout: TimeInterval = 60) async throws -> Data {
    var request = URLRequest(url: url, timeoutInterval: timeout)
    let endpoint = privateEndpoint(for: url)
    if let endpoint {
      #if os(iOS)
      let credential = token ?? SaizenKeychain.get(account: privateCatalogAccount)
      #else
      let credential = token
      #endif
      guard let credential, !credential.isEmpty, !credential.contains(where: \.isWhitespace) else {
        throw ModuleStoreError.privateCatalogAccess
      }
      request = URLRequest(url: endpoint, timeoutInterval: 15)
      request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
      request.setValue("application/vnd.github.raw+json", forHTTPHeaderField: "Accept")
    }
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(for: request, delegate: endpoint == nil ? nil : NoRedirects())
    guard let http = response as? HTTPURLResponse else { throw ModuleFetchError.badResponse }
    guard (200..<300).contains(http.statusCode) else {
      if endpoint != nil, [401, 403, 404].contains(http.statusCode) {
        throw ModuleStoreError.privateCatalogAccess
      }
      throw ModuleStoreError.downloadFailed(http.statusCode)
    }
    return data
  }

  /// User-added HTTPS catalog index URLs (e.g. personal NSFW `index.json`).
  public static func extraCatalogURLs() -> [URL] {
    let raw = UserDefaults.standard.stringArray(forKey: extraCatalogsKey) ?? []
    return raw.compactMap { URL(string: $0) }.filter { $0.scheme?.lowercased() == "https" }
  }

  public static func setExtraCatalogURLs(_ urls: [URL]) {
    let https = urls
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
    var urls = extraCatalogURLs()
    if !urls.contains(where: { $0.absoluteString == url.absoluteString }) {
      urls.append(url)
      setExtraCatalogURLs(urls)
    }
    return extraCatalogURLs()
  }

  @discardableResult
  public static func removeExtraCatalogURL(_ url: URL) -> [URL] {
    let next = extraCatalogURLs().filter { $0.absoluteString != url.absoluteString }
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

  public static func fetchCatalog(from url: URL, token: String? = nil) async throws -> [ModuleCatalogEntry] {
    let data = try await data(for: url, token: token, timeout: 8)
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
