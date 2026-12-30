import NitroUIRuntime
import SaizenEngine
import UIKit

// OAuth callbacks are handled natively. The JS app does not read launch URLs.
final class SceneDelegate: NitroUISceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    for context in connectionOptions.urlContexts {
      _ = SaizenCoreBridge.handleIncomingURL(context.url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    let forwarded = URLContexts.filter { !SaizenCoreBridge.handleIncomingURL($0.url) }
    if !forwarded.isEmpty {
      super.scene(scene, openURLContexts: forwarded)
    }
  }
}