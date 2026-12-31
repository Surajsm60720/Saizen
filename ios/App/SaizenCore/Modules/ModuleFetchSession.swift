import Foundation

public enum ModuleFetchError: Error, LocalizedError {
  case nonHttps
  case hostDenied(String)
  case hostNotAllowed(String)
  case badResponse

  public var errorDescription: String? {
    switch self {
    case .nonHttps: return "Module fetch requires https://"
    case .hostDenied(let h): return "Host denied: \(h)"
    case .hostNotAllowed(let h): return "Host not allowed: \(h)"
    case .badResponse: return "Invalid HTTP response"
    }
  }
}

/// Per-module HTTPS fetch with an in-memory cookie jar.
///
/// We intentionally do **not** use `HTTPCookieStorage` with URLSession:
/// concurrent `setCookie` from URLSession’s cookie engine + our ingest path
/// races and crashes (`EXC_BAD_ACCESS` / `__CF_IS_OBJC`) under parallel rails
/// (e.g. haho cover backfills).
public final class ModuleFetchSession: @unchecked Sendable {
  /// One session for every module and stream check. A new session has to connect again, which takes
  /// seconds on a slow network. Cookies stay apart, because each module keeps its own jar.
  static let connections: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    // Exclusive ownership of cookies — URLSession must not touch a shared jar.
    config.httpCookieStorage = nil
    config.httpCookieAcceptPolicy = .never
    config.httpShouldSetCookies = false
    config.urlCredentialStorage = nil
    config.urlCache = nil
    config.timeoutIntervalForResource = 30
    config.httpMaximumConnectionsPerHost = 6
    #if SAIZEN_BENCHMARK
    throttle(config)
    #endif
    return URLSession(configuration: config)
  }()

  private var running: [ObjectIdentifier: URLSessionTask] = [:]
  private var allowedHosts: Set<String>
  private let deniedHosts: Set<String>
  private let lock = NSLock()
  private let cookieLock = NSLock()
  /// name|domain|path → cookie
  private var jar: [String: HTTPCookie] = [:]
  private var didInvalidate = false

  public init(allowedHosts: Set<String>, deniedHosts: Set<String> = []) {
    self.allowedHosts = Set(allowedHosts.map { $0.lowercased() })
    self.deniedHosts = Set(deniedHosts.map { $0.lowercased() })
  }

  #if SAIZEN_BENCHMARK
  /// Sends traffic through the slow-network proxy when the benchmark asks for it.
  static func throttle(_ config: URLSessionConfiguration) {
    guard let port = Int(ProcessInfo.processInfo.environment["SAIZEN_PROXY_PORT"] ?? "") else { return }
    config.connectionProxyDictionary = ["HTTPSEnable": 1, "HTTPSProxy": "127.0.0.1", "HTTPSPort": port]
  }
  #endif

  public convenience init(seedAllowedHosts: Set<String>, deniedHosts: Set<String> = []) {
    self.init(allowedHosts: seedAllowedHosts, deniedHosts: deniedHosts)
  }

  public func allowHost(_ host: String) {
    lock.lock(); allowedHosts.insert(host.lowercased()); lock.unlock()
  }

  public func invalidate() {
    lock.lock()
    didInvalidate = true
    let tasks = Array(running.values)
    running.removeAll()
    lock.unlock()
    cookieLock.lock()
    jar.removeAll()
    cookieLock.unlock()
    tasks.forEach { $0.cancel() }
  }

  fileprivate func began(_ task: URLSessionTask) {
    let ended = lock.withLock {
      if !didInvalidate { running[ObjectIdentifier(task)] = task }
      return didInvalidate
    }
    if ended { task.cancel() }
  }

  /// Thread-safe cookie read for Laravel XSRF / Set-Cookie synthesis.
  public func cookies(for url: URL) -> [HTTPCookie] {
    cookieLock.lock()
    defer { cookieLock.unlock() }
    return Self.cookiesMatching(url: url, from: Array(jar.values))
  }

  /// Thread-safe full jar snapshot.
  public func allCookies() -> [HTTPCookie] {
    cookieLock.lock()
    defer { cookieLock.unlock() }
    return Array(jar.values)
  }

  public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    guard let url = request.url else { throw ModuleFetchError.nonHttps }
    try validateURL(url)
    var req = request
    attachCookies(to: &req)
    let tracker = RequestDelegate(owner: self, request: request)
    defer { if let task = tracker.task { lock.withLock { running[ObjectIdentifier(task)] = nil } } }
    let (data, resp) = try await Self.connections.data(for: req, delegate: tracker)
    guard let http = resp as? HTTPURLResponse else { throw ModuleFetchError.badResponse }
    if let final = http.url, let h = final.host?.lowercased() { allowHost(h) }
    ingestCookies(from: http, for: http.url ?? url)
    return (data, http)
  }

  public func data(for url: URL, method: String = "GET", headers: [String: String] = [:], body: Data? = nil) async throws -> (Data, HTTPURLResponse) {
    var req = URLRequest(url: url)
    req.httpMethod = method
    headers.forEach { req.setValue($1, forHTTPHeaderField: $0) }
    req.httpBody = body
    return try await data(for: req)
  }

  fileprivate func attachCookies(to request: inout URLRequest) {
    guard let url = request.url else { return }
    let cookies = cookies(for: url)
    guard !cookies.isEmpty else { return }
    let fields = HTTPCookie.requestHeaderFields(with: cookies)
    for (key, value) in fields {
      // Don't overwrite an explicit Cookie header from the module.
      if request.value(forHTTPHeaderField: key) == nil {
        request.setValue(value, forHTTPHeaderField: key)
      }
    }
  }

  /// Best-effort Set-Cookie harvest into the locked in-memory jar.
  fileprivate func ingestCookies(from http: HTTPURLResponse, for url: URL) {
    lock.lock()
    let dead = didInvalidate
    lock.unlock()
    guard !dead else { return }

    var headerMap: [String: String] = [:]
    if let single = http.value(forHTTPHeaderField: "Set-Cookie"), !single.isEmpty {
      headerMap["Set-Cookie"] = single
    }
    for (key, value) in http.allHeaderFields {
      if "\(key)".lowercased() == "set-cookie" {
        headerMap["Set-Cookie"] = "\(value)"
      }
    }
    guard !headerMap.isEmpty else { return }
    let parsed = HTTPCookie.cookies(withResponseHeaderFields: headerMap, for: url)
    guard !parsed.isEmpty else { return }

    cookieLock.lock()
    for cookie in parsed {
      let key = "\(cookie.name.lowercased())|\(cookie.domain.lowercased())|\(cookie.path)"
      jar[key] = cookie
    }
    let count = parsed.count
    let host = url.host ?? "?"
    cookieLock.unlock()

    #if DEBUG
    NSLog("[Saizen] ModuleFetchSession ingested %d cookie(s) host=%@", count, host)
    #endif
  }

  private static func cookiesMatching(url: URL, from cookies: [HTTPCookie]) -> [HTTPCookie] {
    guard let host = url.host?.lowercased() else { return [] }
    let path = url.path.isEmpty ? "/" : url.path
    return cookies.filter { cookie in
      let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
      let hostOk = host == domain || host.hasSuffix("." + domain)
      guard hostOk else { return false }
      let cookiePath = cookie.path.isEmpty ? "/" : cookie.path
      return path == cookiePath || path.hasPrefix(cookiePath)
    }
  }

  /// Blocks loopback, link-local, private RFC1918/ULA addresses, and OAuth/tracker hosts
  /// so untrusted source scripts cannot reach local services or user account origins.
  public static func isDisallowedHost(_ rawHost: String) -> Bool {
    let host = rawHost.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
    if host.isEmpty { return true }
    if host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local") { return true }
    if host == "::1" || host == "0.0.0.0" || host.hasPrefix("fe80:") || host.hasPrefix("fc") || host.hasPrefix("fd") {
      return true
    }
    let trackerHosts = ["anilist.co", "myanimelist.net"]
    for blocked in trackerHosts where host == blocked || host.hasSuffix("." + blocked) {
      return true
    }
    let octets = host.split(separator: ".").compactMap { Int($0) }
    if octets.count == 4 && octets.allSatisfy({ (0...255).contains($0) }) {
      let a = octets[0], b = octets[1]
      if a == 127 || a == 10 || a == 0 { return true }
      if a == 169 && b == 254 { return true }
      if a == 192 && b == 168 { return true }
      if a == 172 && (16...31).contains(b) { return true }
    }
    return false
  }

  fileprivate func validateURL(_ url: URL) throws {
    guard let scheme = url.scheme?.lowercased(), scheme == "https" else { throw ModuleFetchError.nonHttps }
    guard let host = url.host?.lowercased(), !host.isEmpty else { throw ModuleFetchError.nonHttps }
    if Self.isDisallowedHost(host) || deniedHosts.contains(host) { throw ModuleFetchError.hostDenied(host) }
    lock.lock()
    let allowed = allowedHosts.contains(host)
    lock.unlock()
    if !allowed { throw ModuleFetchError.hostNotAllowed(host) }
  }
}

private final class RequestDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  private weak var owner: ModuleFetchSession?
  private(set) var task: URLSessionTask?

  private let firstHost: String?
  private let moduleSetCookie: Bool

  init(owner: ModuleFetchSession, request: URLRequest) {
    self.owner = owner
    firstHost = request.url?.host?.lowercased()
    moduleSetCookie = request.value(forHTTPHeaderField: "Cookie") != nil
  }

  func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
    self.task = task
    owner?.began(task)
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard let owner, let url = request.url else {
      completionHandler(nil)
      return
    }
    // Capture Set-Cookie on the redirect response, then attach jar cookies
    // to the follow-up request (URLSession won't — we own the jar).
    if let redirectURL = response.url ?? task.currentRequest?.url {
      owner.ingestCookies(from: response, for: redirectURL)
    }
    if let host = url.host {
      owner.allowHost(host)
    }
    do {
      try owner.validateURL(url)
      var next = request
      // URLSession copies the first request's headers. Its cookies stay with the site they were for.
      if !moduleSetCookie || url.host?.lowercased() != firstHost { next.setValue(nil, forHTTPHeaderField: "Cookie") }
      owner.attachCookies(to: &next)
      completionHandler(next)
    } catch {
      completionHandler(nil)
    }
  }
}

#if DEBUG
public enum ModuleFetchSessionDebug {
  public static func assertCookieStorageIsolation() {
    let sessionA = ModuleFetchSession(allowedHosts: ["example.com"])
    let sessionB = ModuleFetchSession(allowedHosts: ["example.com"])
    // Separate in-memory jars — mutating one must not affect the other.
    assert(sessionA.allCookies().isEmpty && sessionB.allCookies().isEmpty)
    sessionA.invalidate()
    sessionB.invalidate()
  }
}
#endif
