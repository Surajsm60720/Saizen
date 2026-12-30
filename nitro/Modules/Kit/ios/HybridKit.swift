internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKit: HybridKitSpec {
  private static var sizeObservers: [UUID: any Callback<(), Void>] = [:]
  private static var sizeObserverStarted = false
  private static var toastView: KitToastView?
  private static var toastWork: DispatchWorkItem?
  private static var colorDelegate: KitColorPickerDelegate?

  override init() throws {
    try super.init()
    KitFonts.register()
  }

  static func haptic(kind: HapticKind) throws {
    KitHaptics.play(kind)
  }

  static func clipboardSet(text: String) throws {
    UIPasteboard.general.string = text
  }

  static func clipboardGet() throws -> String {
    return UIPasteboard.general.string ?? ""
  }

  static func alert(title: String, message: String, buttons: [AlertButton]) throws -> any Promise<String> {
    let promise = Promise_swift__String.pending()
    DispatchQueue.main.async {
      guard let presenter = KitPresenter.topViewController() else {
        promise.resolve(result: "cancel")
        return
      }
      let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
      let actions = buttons.isEmpty ? [AlertButton(id: "ok", title: "OK", style: .default)] : buttons
      for button in actions {
        let style: UIAlertAction.Style
        switch button.style {
        case .cancel: style = .cancel
        case .destructive: style = .destructive
        case .default: style = .default
        }
        alert.addAction(UIAlertAction(title: button.title, style: style) { _ in
          promise.resolve(result: button.id)
        })
      }
      presenter.present(alert, animated: true)
    }
    return promise
  }

  static func confirm(
    title: String,
    message: String,
    confirmTitle: String,
    cancelTitle: String,
    destructive: Bool
  ) throws -> any Promise<Bool> {
    let promise = Promise_bool.pending()
    DispatchQueue.main.async {
      guard let presenter = KitPresenter.topViewController() else {
        promise.resolve(result: false)
        return
      }
      let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
      alert.addAction(UIAlertAction(title: cancelTitle, style: .cancel) { _ in
        promise.resolve(result: false)
      })
      alert.addAction(UIAlertAction(title: confirmTitle, style: destructive ? .destructive : .default) { _ in
        promise.resolve(result: true)
      })
      presenter.present(alert, animated: true)
    }
    return promise
  }

  static func menu(title: String, message: String, items: [MenuItem]) throws -> any Promise<String> {
    let promise = Promise_swift__String.pending()
    DispatchQueue.main.async {
      guard let presenter = KitPresenter.topViewController() else {
        promise.resolve(result: "cancel")
        return
      }
      let sheet = UIAlertController(
        title: title.isEmpty ? nil : title,
        message: message.isEmpty ? nil : message,
        preferredStyle: .actionSheet
      )
      for item in items {
        let style: UIAlertAction.Style = item.destructive == true ? .destructive : .default
        let action = UIAlertAction(title: item.title, style: style) { _ in
          promise.resolve(result: item.id)
        }
        action.isEnabled = item.disabled != true
        sheet.addAction(action)
      }
      sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in
        promise.resolve(result: "cancel")
      })
      if let popover = sheet.popoverPresentationController {
        popover.sourceView = presenter.view
        popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
      }
      presenter.present(sheet, animated: true)
    }
    return promise
  }

  static func toast(message: String, durationMs: Double) throws {
    DispatchQueue.main.async {
      guard let window = KitPresenter.keyWindow() else { return }
      toastWork?.cancel()
      toastView?.removeFromSuperview()
      let toast = KitToastView()
      toast.setMessage(message)
      let size = toast.sizeThatFits(window.bounds.size)
      toast.frame = CGRect(
        x: (window.bounds.width - size.width) / 2,
        y: window.safeAreaInsets.top + 8,
        width: size.width,
        height: size.height
      )
      toast.alpha = 0
      window.addSubview(toast)
      toastView = toast
      UIView.animate(withDuration: 0.2) { toast.alpha = 1 }
      let work = DispatchWorkItem {
        UIView.animate(withDuration: 0.2, animations: { toast.alpha = 0 }) { _ in
          toast.removeFromSuperview()
          if toastView === toast { toastView = nil }
        }
      }
      toastWork = work
      DispatchQueue.main.asyncAfter(deadline: .now() + max(durationMs, 400) / 1000, execute: work)
    }
  }

  static func share(text: String, url: String?) throws -> any Promise<Void> {
    let promise = Promise_void.pending()
    DispatchQueue.main.async {
      guard let presenter = KitPresenter.topViewController() else {
        promise.resolve()
        return
      }
      var items: [Any] = [text]
      if let url, let parsed = URL(string: url) {
        items.append(parsed)
      }
      let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
      sheet.completionWithItemsHandler = { _, _, _, _ in
        promise.resolve()
      }
      if let popover = sheet.popoverPresentationController {
        popover.sourceView = presenter.view
        popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
      }
      presenter.present(sheet, animated: true)
    }
    return promise
  }

  static func pickColor(initial: Double) throws -> any Promise<Double?> {
    let promise = Promise_swift__Optional_double_.pending()
    DispatchQueue.main.async {
      guard let presenter = KitPresenter.topViewController() else {
        promise.resolve(result: nil)
        return
      }
      let picker = UIColorPickerViewController()
      picker.supportsAlpha = true
      picker.selectedColor = (try? KitColor.uiColor(initial)) ?? .white
      let delegate = KitColorPickerDelegate()
      delegate.onFinish = { color in
        if let color {
          promise.resolve(result: KitColor.packed(color))
        } else {
          promise.resolve(result: nil)
        }
        colorDelegate = nil
      }
      colorDelegate = delegate
      picker.delegate = delegate
      presenter.present(picker, animated: true)
    }
    return promise
  }

  static func setWindowTint(color: Double) throws {
    let tint = try KitColor.uiColor(color)
    DispatchQueue.main.async {
      KitPresenter.keyWindow()?.tintColor = tint
    }
  }

  static func setInterfaceStyle(style: InterfaceStyle) throws {
    DispatchQueue.main.async {
      let window = KitPresenter.keyWindow()
      switch style {
      case .dark:
        window?.overrideUserInterfaceStyle = .dark
      case .light:
        window?.overrideUserInterfaceStyle = .light
      case .auto:
        window?.overrideUserInterfaceStyle = .unspecified
      }
    }
  }

  static func applyNavigationChrome(
    controller: any HybridViewControllerSpec,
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
    KitFonts.register()
    try KitChromeController.shared.apply(
      controller: controller,
      title: title,
      largeTitle: largeTitle,
      transparent: transparent,
      titleVisible: titleVisible,
      tintColor: tintColor,
      backgroundColor: backgroundColor,
      searchEnabled: searchEnabled,
      searchPlaceholder: searchPlaceholder,
      leftButtons: leftButtons,
      rightButtons: rightButtons,
      onButtonPress: onButtonPress,
      onMenuSelect: onMenuSelect,
      onSearchChange: onSearchChange,
      onSearchSubmit: onSearchSubmit,
      onSearchCancel: onSearchCancel
    )
  }

  static func setNavigationTitleVisible(controller: any HybridViewControllerSpec, visible: Bool) throws {
    KitChromeController.shared.setTitleVisible(controller, visible: visible)
  }

  static func setSearchText(controller: any HybridViewControllerSpec, text: String) throws {
    KitChromeController.shared.setSearchText(controller, text: text)
  }

  static func focusSearch(controller: any HybridViewControllerSpec) throws {
    KitChromeController.shared.focusSearch(controller)
  }

  static func scrollToTop(controller: any HybridViewControllerSpec, animated: Bool) throws {
    KitChromeController.shared.scrollToTop(controller, animated: animated)
  }

  static func scaledSize(style: TextStyleName, baseSize: Double) throws -> Double {
    return KitType.scaledSize(style: style, baseSize: baseSize)
  }

  static func contentSizeCategory() throws -> String {
    return UIApplication.shared.preferredContentSizeCategory.rawValue
  }

  static func addOnContentSizeCategoryChangedListener(listener: any Callback<(), Void>) throws -> ListenerSubscription {
    startSizeObserver()
    let id = UUID()
    sizeObservers[id] = listener
    let remove: any Callback<(), Void> = .native {
      sizeObservers.removeValue(forKey: id)
    }
    return ListenerSubscription(remove: remove)
  }

  static func setRefreshControl(
    controller: any HybridViewControllerSpec,
    refreshing: Bool,
    tintColor: Double,
    onRefresh: (any Callback<(), Void>)?
  ) throws {
    try KitRefresh.set(controller: controller, refreshing: refreshing, tintColor: tintColor, onRefresh: onRefresh)
  }

  static func hasFont(name: String) throws -> Bool {
    KitFonts.hasFont(name)
  }

  private static func startSizeObserver() {
    guard sizeObserverStarted == false else { return }
    sizeObserverStarted = true
    NotificationCenter.default.addObserver(
      forName: UIContentSizeCategory.didChangeNotification,
      object: nil,
      queue: .main
    ) { _ in
      for listener in sizeObservers.values {
        try? listener.callSync(())
      }
    }
  }
}
