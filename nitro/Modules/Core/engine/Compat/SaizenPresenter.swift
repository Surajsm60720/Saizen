import UIKit
import ObjectiveC

/// Finds the presenter plugins should use: the topmost presented controller of the key window.
enum SaizenPresenter {
  private static var playerWindow: UIWindow?
  private static weak var playerRoot: UIViewController?

  static func install() {
    UIViewController.saizenInstallPresentationWait()
  }

  static func keyWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    if let key = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow && $0 !== playerWindow }) {
      return key
    }
    return scenes.flatMap(\.windows).first(where: { $0 !== playerWindow })
  }

  static func topmost() -> UIViewController? {
    guard var presenter = keyWindow()?.rootViewController else { return nil }
    while let presented = presenter.presentedViewController, !presented.isBeingDismissed {
      presenter = presented
    }
    if presenter.isBeingDismissed, let parent = presenter.presentingViewController {
      return parent
    }
    return presenter
  }

  /// Wait until in-flight sheet dismissals finish, then hand back a stable presenter.
  /// Player UI itself is hosted in a separate window so a sheet dismiss cannot take it down.
  static func whenReadyForPlayback(_ body: @escaping (UIViewController?) -> Void) {
    let run = {
      guard let presenter = topmost() ?? keyWindow()?.rootViewController else {
        body(nil)
        return
      }
      if presenter.isBeingDismissed || presenter.presentedViewController?.isBeingDismissed == true {
        waitForDismissal(from: presenter) {
          whenReadyForPlayback(body)
        }
        return
      }
      body(presenter)
    }
    if Thread.isMainThread {
      run()
    } else {
      DispatchQueue.main.async(execute: run)
    }
  }

  static func presentPlayer(_ viewController: UIViewController, from presenter: UIViewController) {
    let show = {
      dismissPlayer(animated: false, completion: nil)
      guard let scene = presenter.view.window?.windowScene
              ?? keyWindow()?.windowScene
              ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
      else {
        presenter.present(viewController, animated: true)
        return
      }
      let window = UIWindow(windowScene: scene)
      window.windowLevel = .normal + 1
      window.rootViewController = viewController
      window.makeKeyAndVisible()
      playerWindow = window
      playerRoot = viewController
    }
    if Thread.isMainThread {
      show()
    } else {
      DispatchQueue.main.async(execute: show)
    }
  }

  static func isHostingPlayer(_ viewController: UIViewController?) -> Bool {
    guard let viewController, let playerRoot else { return false }
    return viewController === playerRoot || viewController.view.window === playerWindow
  }

  static func dismissPlayer(animated: Bool, completion: (() -> Void)?) {
    guard let window = playerWindow else {
      completion?()
      return
    }
    let finish = {
      // UIKit calls dismiss on the root while detaching it. Drop ownership
      // first so the controller forwards that callback to UIKit exactly once.
      if playerWindow === window {
        playerRoot = nil
        playerWindow = nil
        window.isHidden = true
        window.rootViewController = nil
        keyWindow()?.makeKey()
      }
      completion?()
    }
    if animated, let root = window.rootViewController {
      UIView.animate(withDuration: 0.25, animations: {
        root.view.alpha = 0
      }, completion: { _ in
        finish()
      })
    } else {
      finish()
    }
  }

  private static func waitForDismissal(from presenter: UIViewController, resume: @escaping () -> Void) {
    if let coordinator = presenter.transitionCoordinator ?? presenter.presentedViewController?.transitionCoordinator {
      coordinator.animate(alongsideTransition: nil) { _ in
        DispatchQueue.main.async(execute: resume)
      }
      return
    }
    DispatchQueue.main.async(execute: resume)
  }
}

extension UIViewController {
  private static var saizenDidSwizzlePresent = false

  static func saizenInstallPresentationWait() {
    guard !saizenDidSwizzlePresent else { return }
    saizenDidSwizzlePresent = true
    let original = #selector(UIViewController.present(_:animated:completion:))
    let replacement = #selector(UIViewController.saizen_present(_:animated:completion:))
    guard
      let originalMethod = class_getInstanceMethod(UIViewController.self, original),
      let replacementMethod = class_getInstanceMethod(UIViewController.self, replacement)
    else { return }
    method_exchangeImplementations(originalMethod, replacementMethod)
  }

  @objc func saizen_present(
    _ viewControllerToPresent: UIViewController,
    animated flag: Bool,
    completion: (() -> Void)?
  ) {
    if saizenMustWaitForDismissal {
      saizenWaitForDismissal { [weak self] in
        self?.saizen_present(viewControllerToPresent, animated: flag, completion: completion)
      }
      return
    }
    saizen_present(viewControllerToPresent, animated: flag, completion: completion)
  }

  private var saizenMustWaitForDismissal: Bool {
    if isBeingDismissed { return true }
    if presentedViewController?.isBeingDismissed == true { return true }
    if let coordinator = transitionCoordinator, coordinator.isAnimated {
      if isBeingDismissed || presentedViewController?.isBeingDismissed == true {
        return true
      }
    }
    return false
  }

  private func saizenWaitForDismissal(_ resume: @escaping () -> Void) {
    if let coordinator = transitionCoordinator ?? presentedViewController?.transitionCoordinator {
      coordinator.animate(alongsideTransition: nil) { _ in
        DispatchQueue.main.async(execute: resume)
      }
      return
    }
    DispatchQueue.main.async(execute: resume)
  }
}
