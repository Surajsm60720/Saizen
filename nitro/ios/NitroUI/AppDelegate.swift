import NitroUIApp
import NitroUIDev
import NitroUIRuntime
import SaizenEngine
import UIKit

@main
final class AppDelegate: NitroUIAppDelegate {
  override var runtimeModules: [RuntimeModule] {
    return .app + .installed
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    SaizenCoreBridge.ensureStorage()
    SaizenCoreBridge.start()
    if let url = launchOptions?[.url] as? URL {
      _ = SaizenCoreBridge.handleIncomingURL(url)
    }
    registerDevLoader()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func application(
    _ application: UIApplication,
    handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    SaizenCoreBridge.handleBackgroundSession(
      identifier: identifier,
      completionHandler: completionHandler
    )
  }

  func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    return SaizenCoreBridge.handleIncomingURL(url)
  }
}
