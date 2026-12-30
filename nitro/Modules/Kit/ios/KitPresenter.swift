internal import NitroUIRenderer
internal import UIKit

enum KitPresenter {
  static func keyWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for scene in scenes {
      if let window = scene.windows.first(where: { $0.isKeyWindow }) {
        return window
      }
    }
    return scenes.first?.windows.first
  }

  static func topViewController() -> UIViewController? {
    guard var controller = keyWindow()?.rootViewController else { return nil }
    while let presented = controller.presentedViewController {
      controller = presented
    }
    return visible(from: controller)
  }

  static func uiController(from hybrid: any HybridViewControllerSpec) -> UIViewController? {
    (hybrid as? HybridViewController)?.viewController
  }

  /// Walks to the controller owned by a `UINavigationController`, if one exists.
  static func screenController(from hybrid: any HybridViewControllerSpec) -> UIViewController? {
    guard let start = uiController(from: hybrid) else { return nil }
    var current = start
    while let parent = current.parent {
      if parent is UINavigationController {
        return current
      }
      current = parent
    }
    if let nav = start.navigationController {
      var walker: UIViewController? = start
      while let node = walker {
        if nav.viewControllers.contains(where: { $0 === node }) {
          return node
        }
        walker = node.parent
      }
    }
    return start
  }

  static func firstScrollView(in view: UIView) -> UIScrollView? {
    var fallback: UIScrollView?
    func walk(_ node: UIView) -> UIScrollView? {
      if let scroll = node as? UIScrollView, scroll.isScrollEnabled {
        let vertical = scroll.alwaysBounceVertical
          || scroll.contentSize.height > scroll.bounds.height + 1
          || scroll.bounds.height >= scroll.bounds.width
        if vertical {
          return scroll
        }
        if fallback == nil {
          fallback = scroll
        }
      }
      for child in node.subviews {
        if let found = walk(child) {
          return found
        }
      }
      return nil
    }
    return walk(view) ?? fallback
  }

  private static func visible(from controller: UIViewController) -> UIViewController {
    if let nav = controller as? UINavigationController, let shown = nav.visibleViewController {
      return visible(from: shown)
    }
    if let tab = controller as? UITabBarController, let selected = tab.selectedViewController {
      return visible(from: selected)
    }
    for child in controller.children.reversed() {
      if child.viewIfLoaded?.window != nil {
        return visible(from: child)
      }
    }
    return controller
  }
}
