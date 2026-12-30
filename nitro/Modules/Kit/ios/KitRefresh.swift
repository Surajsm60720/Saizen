internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

enum KitRefresh {
  private final class Binding {
    var onRefresh: (any Callback<(), Void>)?
    weak var control: UIRefreshControl?
    var hook: KitAttachHook?
    var pending: (() -> Void)?
  }

  private static var bindings: [ObjectIdentifier: Binding] = [:]

  static func set(
    controller hybrid: any HybridViewControllerSpec,
    refreshing: Bool,
    tintColor: Double,
    onRefresh: (any Callback<(), Void>)?
  ) throws {
    guard let screen = KitPresenter.screenController(from: hybrid) else { return }
    let id = ObjectIdentifier(screen)
    let binding = bindings[id] ?? Binding()
    bindings[id] = binding
    binding.onRefresh = onRefresh

    let work: () -> Void = {
      try? apply(screen: screen, binding: binding, refreshing: refreshing, tintColor: tintColor, onRefresh: onRefresh)
    }

    if screen.viewIfLoaded?.window == nil {
      binding.pending = work
      if binding.hook == nil {
        let hook = KitAttachHook(frame: .zero)
        hook.onAttach = {
          binding.pending?()
          binding.pending = nil
        }
        screen.view.addSubview(hook)
        binding.hook = hook
      }
      return
    }
    work()
  }

  private static func apply(
    screen: UIViewController,
    binding: Binding,
    refreshing: Bool,
    tintColor: Double,
    onRefresh: (any Callback<(), Void>)?
  ) throws {
    guard let scroll = KitPresenter.firstScrollView(in: screen.view) else { return }
    if onRefresh == nil {
      scroll.refreshControl = nil
      binding.control = nil
      return
    }
    let refresh = scroll.refreshControl ?? UIRefreshControl()
    refresh.tintColor = try KitColor.uiColor(tintColor)
    refresh.removeTarget(nil, action: nil, for: .valueChanged)
    refresh.addAction(UIAction { [weak binding] _ in
      try? binding?.onRefresh?.callSync(())
    }, for: .valueChanged)
    scroll.refreshControl = refresh
    scroll.alwaysBounceVertical = true
    binding.control = refresh
    screen.setContentScrollView(scroll, for: .top)
    if refreshing && refresh.isRefreshing == false {
      refresh.beginRefreshing()
    } else if refreshing == false && refresh.isRefreshing {
      refresh.endRefreshing()
    }
  }
}
