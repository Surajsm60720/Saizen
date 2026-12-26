import UIKit
import WebKit
import Capacitor

/// Forwards Cap's WKNavigationDelegate and reloads when the WebContent process dies.
/// Without this, Capacitor leaves a zombie page (no CSS / dead JS) until a full app restart.
final class SaizenWebContentReloadProxy: NSObject, WKNavigationDelegate {
    weak var forward: WKNavigationDelegate?
    private var reloading = false

    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        return forward?.responds(to: aSelector) ?? false
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let forward, forward.responds(to: aSelector) { return forward }
        return super.forwardingTarget(for: aSelector)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        NSLog("[Saizen] WKWebView content process terminated — reloading to restore CSS/JS")
        forward?.webViewWebContentProcessDidTerminate?(webView)
        guard !reloading else { return }
        reloading = true
        DispatchQueue.main.async { [weak self, weak webView] in
            defer { self?.reloading = false }
            guard let webView else { return }
            if let url = webView.url {
                webView.load(URLRequest(url: url))
            } else {
                webView.reload()
            }
        }
    }
}

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    private var webViewConfigObserver: NSObjectProtocol?
    private var webContentReloadProxy: SaizenWebContentReloadProxy?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        SaizenStorage.ensureDirectories()
        window?.backgroundColor = Self.saizenBackground
        webViewConfigObserver = NotificationCenter.default.addObserver(
            forName: .saizenConfigureWebView,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.configureWebViewAppearance()
        }
        // Fallback if scene connect is delayed (legacy path).
        DispatchQueue.main.async { [weak self] in
            self?.configureWebViewAppearance()
        }
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
        config.delegateClass = SceneDelegate.self
        return config
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {}

    func application(
      _ application: UIApplication,
      handleEventsForBackgroundURLSession identifier: String,
      completionHandler: @escaping () -> Void
    ) {
      DownloadCoordinator.shared.handleBackgroundSession(
        identifier: identifier,
        completionHandler: completionHandler
      )
    }

    // Kept for Cap 7 / pre-scene cold starts; unused once UIApplicationSceneManifest is active.
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        _ = AuthSession.handleIncomingURL(url)
        if AnilistCallback.isAniList(url) { return true }
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

    /// Charcoal matching apps/web theme (`#141416`) — prevents black rubber-band bars.
    private static let saizenBackground = UIColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 1)

    private func configureWebViewAppearance() {
        let keyWindow =
            window
            ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
            ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first

        guard let root = keyWindow?.rootViewController?.view,
              let webView = findWebView(in: root)
        else { return }

        let bg = Self.saizenBackground
        keyWindow?.backgroundColor = bg
        window?.backgroundColor = bg
        root.backgroundColor = bg
        webView.isOpaque = true
        webView.backgroundColor = bg
        webView.scrollView.backgroundColor = bg
        webView.scrollView.bounces = false
        webView.scrollView.alwaysBounceVertical = false
        webView.scrollView.alwaysBounceHorizontal = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        // Prevent pinch / sticky focus-zoom trapping the UI at >1x scale
        webView.scrollView.minimumZoomScale = 1
        webView.scrollView.maximumZoomScale = 1
        webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        if abs(webView.scrollView.zoomScale - 1) > 0.001 {
            webView.scrollView.setZoomScale(1, animated: false)
        }
        // Edge swipe ↔ history (SPA pushState entries) — replaces in-app Back buttons
        webView.allowsBackForwardNavigationGestures = true
        installWebContentReloadProxy(on: webView)
        #if DEBUG
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        #endif
    }

    private func installWebContentReloadProxy(on webView: WKWebView) {
        if let existing = webContentReloadProxy, webView.navigationDelegate === existing {
            return
        }
        let proxy = SaizenWebContentReloadProxy()
        // Keep Cap's handler (bridge reset, scheme policy) as the forward target.
        if let current = webView.navigationDelegate, !(current is SaizenWebContentReloadProxy) {
            proxy.forward = current
        } else if let existing = webContentReloadProxy?.forward {
            proxy.forward = existing
        }
        webContentReloadProxy = proxy
        webView.navigationDelegate = proxy
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let webView = view as? WKWebView { return webView }
        for subview in view.subviews {
            if let found = findWebView(in: subview) { return found }
        }
        return nil
    }
}
