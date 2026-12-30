internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class KitChromeController {
  static let shared = KitChromeController()

  private final class State {
    var searchDelegate = KitSearchDelegate()
    var searchController: UISearchController?
    var onButtonPress: (any Callback<String, Void>)?
    var onMenuSelect: (any Callback<(String, String), Void>)?
    var lastTitle = ""
    var lastTransparent = false
    var lastTint = UIColor.white
    var lastBackground = UIColor.black
    var pending: (() -> Void)?
    var hook: KitAttachHook?
    weak var owner: UIViewController?
    var accent = UIColor.white
  }

  private var states: [ObjectIdentifier: State] = [:]

  func apply(
    controller hybrid: any HybridViewControllerSpec,
    title: String,
    largeTitle: Bool,
    transparent: Bool,
    titleVisible: Bool,
    tintColor: Double,
    backgroundColor: Double,
    searchEnabled: Bool,
    searchPlaceholder: String,
    leftButtons: [BarButton],
    rightButtons: [BarButton],
    onButtonPress: any Callback<String, Void>,
    onMenuSelect: any Callback<(String, String), Void>,
    onSearchChange: any Callback<String, Void>,
    onSearchSubmit: any Callback<String, Void>,
    onSearchCancel: any Callback<(), Void>
  ) throws {
    guard let screen = KitPresenter.screenController(from: hybrid) else { return }
    let state = state(for: screen)
    state.onButtonPress = onButtonPress
    state.onMenuSelect = onMenuSelect
    state.searchDelegate.onChange = { query in
      try? onSearchChange.callSync(query)
    }
    state.searchDelegate.onSubmit = { query in
      try? onSearchSubmit.callSync(query)
    }
    state.searchDelegate.onCancel = {
      try? onSearchCancel.callSync(())
    }
    state.lastTitle = title
    state.lastTransparent = transparent
    state.accent = try KitColor.uiColor(tintColor)
    state.lastBackground = try KitColor.uiColor(backgroundColor)

    let work: () -> Void = { [weak self, weak screen] in
      guard let screen else { return }
      self?.applyNow(
        screen: screen,
        state: state,
        title: title,
        largeTitle: largeTitle,
        transparent: transparent,
        titleVisible: titleVisible,
        searchEnabled: searchEnabled,
        searchPlaceholder: searchPlaceholder,
        leftButtons: leftButtons,
        rightButtons: rightButtons
      )
    }

    if screen.navigationController == nil || screen.viewIfLoaded?.window == nil {
      state.pending = work
      attachHook(to: screen, state: state)
      DispatchQueue.main.async { [weak screen] in
        guard let screen, screen.navigationController != nil else { return }
        let current = self.state(for: screen)
        current.pending?()
        current.pending = nil
      }
      return
    }
    state.pending = nil
    work()
  }

  func setTitleVisible(_ hybrid: any HybridViewControllerSpec, visible: Bool) {
    guard let screen = KitPresenter.screenController(from: hybrid) else { return }
    let state = state(for: screen)
    let show = visible || state.lastTransparent == false
    screen.navigationItem.title = show ? state.lastTitle : ""
    if let nav = screen.navigationController, isVisible(screen, in: nav) {
      applyAppearance(on: screen, nav: nav, transparent: state.lastTransparent, titleVisible: show, state: state)
    }
  }

  func setSearchText(_ hybrid: any HybridViewControllerSpec, text: String) {
    guard let screen = KitPresenter.screenController(from: hybrid) else { return }
    let state = state(for: screen)
    let search = state.searchController ?? UISearchController(searchResultsController: nil)
    state.searchController = search
    guard (search.searchBar.text ?? "") != text else { return }
    state.searchDelegate.last = text
    search.searchBar.text = text
  }

  func focusSearch(_ hybrid: any HybridViewControllerSpec) {
    guard let screen = KitPresenter.screenController(from: hybrid) else { return }
    _ = state(for: screen).searchController?.searchBar.becomeFirstResponder()
  }

  func scrollToTop(_ hybrid: any HybridViewControllerSpec, animated: Bool) {
    guard let screen = KitPresenter.screenController(from: hybrid),
          let scroll = KitPresenter.firstScrollView(in: screen.view) else { return }
    let top = CGPoint(x: 0, y: -scroll.adjustedContentInset.top)
    scroll.setContentOffset(top, animated: animated)
  }

  private func applyNow(
    screen: UIViewController,
    state: State,
    title: String,
    largeTitle: Bool,
    transparent: Bool,
    titleVisible: Bool,
    searchEnabled: Bool,
    searchPlaceholder: String,
    leftButtons: [BarButton],
    rightButtons: [BarButton]
  ) {
    guard let nav = screen.navigationController else { return }
    let visible = isVisible(screen, in: nav)

    screen.navigationItem.largeTitleDisplayMode = .never
    screen.navigationItem.title = (transparent && titleVisible == false) ? "" : title
    screen.view.tintColor = state.accent
    screen.navigationItem.backButtonDisplayMode = .minimal
    screen.navigationItem.leftBarButtonItems = leftButtons.map { makeItem($0, state: state) }
    screen.navigationItem.rightBarButtonItems = rightButtons.map { makeItem($0, state: state) }

    if searchEnabled {
      let search = state.searchController ?? UISearchController(searchResultsController: nil)
      search.searchResultsUpdater = state.searchDelegate
      search.searchBar.delegate = state.searchDelegate
      search.obscuresBackgroundDuringPresentation = false
      search.searchBar.placeholder = searchPlaceholder
      search.searchBar.tintColor = state.accent
      state.searchController = search
      screen.navigationItem.searchController = search
      screen.navigationItem.hidesSearchBarWhenScrolling = false
      if #available(iOS 16.0, *) {
        screen.navigationItem.preferredSearchBarPlacement = .stacked
      }
      screen.definesPresentationContext = true
    } else {
      screen.navigationItem.searchController = nil
    }

    if let scroll = KitPresenter.firstScrollView(in: screen.view) {
      screen.setContentScrollView(scroll, for: .top)
    }

    applyAppearance(on: screen, nav: nav, transparent: transparent, titleVisible: titleVisible || transparent == false, state: state)

    if visible || nav.viewControllers.last === screen {
      nav.navigationBar.tintColor = state.lastTint
    }
  }

  private func applyAppearance(
    on screen: UIViewController,
    nav: UINavigationController,
    transparent: Bool,
    titleVisible: Bool,
    state: State
  ) {
    if transparent {
      let appearance = UINavigationBarAppearance()
      appearance.configureWithTransparentBackground()
      if titleVisible {
        appearance.backgroundColor = state.lastBackground.withAlphaComponent(0.01)
      }
      appearance.shadowColor = .clear
      appearance.shadowImage = UIImage()
      appearance.titleTextAttributes = [.foregroundColor: state.lastTint]
      appearance.largeTitleTextAttributes = [.foregroundColor: state.lastTint]
      screen.navigationItem.standardAppearance = titleVisible ? nil : appearance
      screen.navigationItem.scrollEdgeAppearance = appearance
      screen.navigationItem.compactAppearance = appearance
    } else {
      // Leave the system bar so large titles and the iOS 26 scroll-edge effect can run.
      screen.navigationItem.standardAppearance = nil
      screen.navigationItem.scrollEdgeAppearance = nil
      screen.navigationItem.compactAppearance = nil
      if isVisible(screen, in: nav) {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.shadowColor = .clear
        appearance.shadowImage = UIImage()
        appearance.titleTextAttributes = [.foregroundColor: state.lastTint]
        appearance.largeTitleTextAttributes = [.foregroundColor: state.lastTint]
        if #available(iOS 26.0, *) {
          nav.navigationBar.standardAppearance = appearance
          nav.navigationBar.scrollEdgeAppearance = nil
          nav.navigationBar.compactAppearance = appearance
        } else {
          appearance.backgroundColor = state.lastBackground
          nav.navigationBar.standardAppearance = appearance
          nav.navigationBar.scrollEdgeAppearance = appearance
          nav.navigationBar.compactAppearance = appearance
        }
        nav.navigationBar.shadowImage = UIImage()
      }
    }
  }

  private func isVisible(_ screen: UIViewController, in nav: UINavigationController) -> Bool {
    nav.topViewController === screen
      || nav.visibleViewController === screen
      || nav.viewControllers.last === screen
  }

  private func state(for screen: UIViewController) -> State {
    let id = ObjectIdentifier(screen)
    if let existing = states[id], existing.owner === screen {
      return existing
    }
    states = states.filter { $0.value.owner != nil }
    let created = State()
    created.owner = screen
    states[id] = created
    return created
  }

  private func attachHook(to screen: UIViewController, state: State) {
    if state.hook == nil {
      let hook = KitAttachHook(frame: .zero)
      hook.onAttach = { [weak self, weak screen] in
        guard let self, let screen else { return }
        let current = self.state(for: screen)
        current.pending?()
        current.pending = nil
      }
      screen.view.addSubview(hook)
      state.hook = hook
    }
  }

  private func makeItem(_ button: BarButton, state: State) -> UIBarButtonItem {
    let item: UIBarButtonItem
    if let menuItems = button.menu, menuItems.isEmpty == false {
      let menu = UIMenu(children: menuItems.map { makeAction($0, buttonId: button.id, state: state) })
      if let symbol = button.symbol, let image = UIImage(systemName: symbol) {
        item = UIBarButtonItem(image: image, menu: menu)
      } else {
        item = UIBarButtonItem(title: button.title, menu: menu)
      }
    } else if let symbol = button.symbol, let image = UIImage(systemName: symbol) {
      item = UIBarButtonItem(image: image, primaryAction: UIAction { [weak state] _ in
        try? state?.onButtonPress?.callSync(button.id)
      })
    } else {
      item = UIBarButtonItem(title: button.title, primaryAction: UIAction { [weak state] _ in
        try? state?.onButtonPress?.callSync(button.id)
      })
    }
    item.accessibilityLabel = button.accessibilityLabel ?? button.title ?? button.symbol
    if button.prominent == true {
      if #available(iOS 26.0, *) {
        item.style = .prominent
      } else {
        item.style = .done
      }
    }
    item.isEnabled = button.disabled != true
    if button.prominent == true { item.tintColor = state.accent }
    if let badge = button.badge, badge.isEmpty == false {
      item.accessibilityValue = badge
      if #available(iOS 26.0, *) {
        item.badge = MainActor.assumeIsolated { UIBarButtonItem.Badge.indicator() }
      } else {
        item.tintColor = state.accent
      }
    }
    return item
  }

  private func makeAction(_ item: MenuItem, buttonId: String, state: State) -> UIAction {
    var attributes: UIMenuElement.Attributes = []
    if item.destructive == true { attributes.insert(.destructive) }
    if item.disabled == true { attributes.insert(.disabled) }
    let image = item.symbol.flatMap { UIImage(systemName: $0) }
    return UIAction(title: item.title, image: image, attributes: attributes, state: item.checked == true ? .on : .off) { [weak state] _ in
      try? state?.onMenuSelect?.callSync((buttonId, item.id))
    }
  }
}
