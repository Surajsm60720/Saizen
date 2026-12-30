internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitPressable: HybridKitPressableSpec {
  typealias AllowedChildrenType = any View

  let control = KitPressableControl()
  var view: UIView { control }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  override init() throws {
    try super.init()
    control.onPress = { [weak self] in
      try? self?.onPress?.callSync(())
    }
    control.onLongPress = nil
    control.menuProvider = { [weak self] in
      guard let self, self.contextMenu.isEmpty == false else { return nil }
      return KitMenuFactory.menu(items: self.contextMenu) { id in
        try? self.onMenuSelect?.callSync(id)
      }
    }
    control.tapMenuProvider = { [weak self] in
      guard let self, self.tapMenu.isEmpty == false else { return nil }
      return KitMenuFactory.menu(items: self.tapMenu) { id in
        try? self.onMenuSelect?.callSync(id)
      }
    }
  }

  var disabled: Bool = false {
    didSet { control.disabled = disabled }
  }

  var accessibilityLabelText: String = "" {
    didSet { applyAccessibility() }
  }

  var accessibilityTraitsList: [PressableTrait] = [.button] {
    didSet { control.accessibilityTraits = traits(from: accessibilityTraitsList) }
  }

  var contextMenu: [MenuItem] = [] {
    didSet { control.setContextMenuEnabled(contextMenu.isEmpty == false) }
  }

  var tapMenu: [MenuItem] = [] {
    didSet {
      control.tapMenuProvider = { [weak self] in
        guard let self, self.tapMenu.isEmpty == false else { return nil }
        return KitMenuFactory.menu(items: self.tapMenu) { id in
          try? self.onMenuSelect?.callSync(id)
        }
      }
    }
  }

  var onPress: (any Callback<(), Void>)?
  var onLongPress: (any Callback<(), Void>)? {
    didSet {
      if onLongPress == nil {
        control.onLongPress = nil
      } else {
        control.onLongPress = { [weak self] in
          try? self?.onLongPress?.callSync(())
        }
      }
    }
  }
  var onMenuSelect: (any Callback<String, Void>)?

  func afterUpdate() throws {
    applyAccessibility()
  }

  private func applyAccessibility() {
    if accessibilityLabelText.isEmpty == false {
      control.accessibilityLabel = accessibilityLabelText
    } else {
      control.accessibilityLabel = control.derivedAccessibilityLabel()
    }
  }

  private func traits(from list: [PressableTrait]) -> UIAccessibilityTraits {
    var traits: UIAccessibilityTraits = []
    for item in list {
      switch item {
      case .button: traits.insert(.button)
      case .link: traits.insert(.link)
      case .header: traits.insert(.header)
      case .image: traits.insert(.image)
      case .selected: traits.insert(.selected)
      case .adjustable: traits.insert(.adjustable)
      }
    }
    if disabled { traits.insert(.notEnabled) }
    return traits
  }
}
