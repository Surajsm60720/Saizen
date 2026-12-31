import Foundation
import Network
import Security
import UIKit

public enum SaizenCoreError: LocalizedError {
  case message(String)

  public var errorDescription: String? {
    switch self {
    case .message(let text):
      return text
    }
  }
}

/// Public entry for the Nitro HybridObject and the host app.
public enum SaizenCoreBridge {
  private static let lock = NSLock()
  /// Capacitor invoked plugins on one serial `bridge` queue so call order stayed stable.
  private static let pluginQueue = DispatchQueue(label: "app.saizen.plugin")
  private static let networkQueue = DispatchQueue(label: "app.saizen.network")
  private static var started = false
  private static var plugins: [String: CAPPlugin & CAPBridgedPlugin] = [:]
  private static var eventHandler: ((String, String) -> Void)?
  private static var pathMonitor: NWPathMonitor?
  private static var networkOnline = true

  public static func start() {
    lock.lock()
    if started {
      lock.unlock()
      return
    }
    started = true
    lock.unlock()

    let boot = {
      SaizenPresenter.install()
      SaizenStorage.ensureDirectories()
      register(SaizenAuthPlugin())
      register(SaizenPlayerPlugin())
      register(SaizenModulesPlugin())
      register(SaizenTorrentPlugin())
      startNetworkMonitor()
    }

    if Thread.isMainThread {
      boot()
    } else {
      DispatchQueue.main.sync(execute: boot)
    }
  }

  public static func invoke(plugin: String, method: String, argsJson: String) async throws -> String {
    start()
    lock.lock()
    let found = plugins[plugin]
    lock.unlock()
    guard let found else {
      throw SaizenCoreError.message("Unknown plugin: \(plugin)")
    }
    guard found.method(named: method) != nil else {
      throw SaizenCoreError.message("Unknown method: \(method)")
    }

    let options = JSONSanitize.parseObject(argsJson)
    return try await withCheckedThrowingContinuation { continuation in
      let call = CAPPluginCall(
        callbackId: UUID().uuidString,
        methodName: method,
        options: options,
        onResolve: { data in
          continuation.resume(returning: JSONSanitize.encode(data))
        },
        onReject: { message in
          continuation.resume(throwing: SaizenCoreError.message(message))
        }
      )
      let selector = NSSelectorFromString(method + ":")
      guard found.responds(to: selector) else {
        call.reject("Unknown method: \(method)")
        return
      }
      pluginQueue.async {
        found.perform(selector, with: call)
      }
    }
  }

  public static func setEventHandler(_ handler: ((String, String) -> Void)?) {
    lock.lock()
    eventHandler = handler
    let currentOnline = networkOnline
    lock.unlock()
    if let handler {
      handler("networkStatus", JSONSanitize.encode(["online": currentOnline]))
    }
  }

  public static var isOnline: Bool {
    lock.lock()
    defer { lock.unlock() }
    return networkOnline
  }

  private static func startNetworkMonitor() {
    lock.lock()
    if pathMonitor != nil {
      lock.unlock()
      return
    }
    let monitor = NWPathMonitor()
    pathMonitor = monitor
    lock.unlock()

    monitor.pathUpdateHandler = { path in
      let nextOnline = path.status == .satisfied
      lock.lock()
      let changed = networkOnline != nextOnline
      networkOnline = nextOnline
      lock.unlock()
      if changed {
        emit(event: "networkStatus", payload: ["online": nextOnline])
      }
    }
    monitor.start(queue: networkQueue)
  }

  static func emit(event: String, payload: [String: Any]) {
    lock.lock()
    let handler = eventHandler
    lock.unlock()
    handler?(event, JSONSanitize.encode(payload))
  }

  public static func randomHex(bytes: Double) throws -> String {
    guard bytes.isFinite, bytes >= 0, bytes <= 1024, bytes.rounded(.towardZero) == bytes else {
      throw SaizenCoreError.message("randomHex requires a whole byte count between 0 and 1024")
    }
    let count = Int(bytes)
    if count == 0 { return "" }
    var buffer = [UInt8](repeating: 0, count: count)
    let status = SecRandomCopyBytes(kSecRandomDefault, count, &buffer)
    guard status == errSecSuccess else {
      throw SaizenCoreError.message("Could not generate random bytes")
    }
    return buffer.map { String(format: "%02x", $0) }.joined()
  }

  public static func isPrivateCallbackURL(_ url: URL) -> Bool {
    let scheme = (url.scheme ?? "").lowercased()
    if scheme == "saizen" { return true }
    let raw = url.absoluteString.lowercased()
    return raw.contains("access_token=") || raw.contains("refresh_token=")
  }

  public static func handleIncomingURL(_ url: URL) -> Bool {
    start()
    _ = AuthSession.handleIncomingURL(url)
    return isPrivateCallbackURL(url)
  }

  public static func handleBackgroundSession(identifier: String, completionHandler: @escaping () -> Void) {
    start()
    DownloadCoordinator.shared.handleBackgroundSession(
      identifier: identifier,
      completionHandler: completionHandler
    )
  }

  public static func ensureStorage() {
    SaizenStorage.ensureDirectories()
  }

  private static func register(_ plugin: CAPPlugin & CAPBridgedPlugin) {
    plugin.bridge = SaizenBridge.shared
    plugin.pluginId = plugin.identifier
    plugin.pluginName = plugin.jsName
    plugin.load()
    lock.lock()
    plugins[plugin.jsName] = plugin
    lock.unlock()
  }
}
