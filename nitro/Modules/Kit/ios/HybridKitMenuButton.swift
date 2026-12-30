internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitMenuButton: HybridKitMenuButtonSpec {
  typealias AllowedChildrenType = Never

  let button: UIButton
  var view: UIView { button }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  override init() throws {
    let button = UIButton(type: .system)
    self.button = button
    layoutNode = KitControlLayout.node(for: button)
    try super.init()
    button.showsMenuAsPrimaryAction = true
    apply()
  }

  var title: String = "" {
    didSet {
      apply()
      layoutNode.markDirty()
    }
  }

  var symbol: String = "" {
    didSet {
      apply()
      layoutNode.markDirty()
    }
  }

  var items: [MenuItem] = [] {
    didSet { apply() }
  }

  var enabled: Bool = true {
    didSet { button.isEnabled = enabled }
  }

  var tintColor: Double = 0xffffffff {
    didSet { button.tintColor = try? KitColor.uiColor(tintColor) }
  }

  var variant: String = "plain" {
    didSet { apply() }
  }

  var onSelect: (any Callback<String, Void>)?

  private func apply() {
    button.menu = KitMenuFactory.menu(items: items) { [weak self] id in
      try? self?.onSelect?.callSync(id)
    }
    var config: UIButton.Configuration = variant == "filled" ? .filled() : .plain()
    if title.isEmpty == false { config.title = title }
    if symbol.isEmpty == false { config.image = UIImage(systemName: symbol) }
    config.baseForegroundColor = button.tintColor
    if variant == "filled" {
      config.baseBackgroundColor = UIColor.white.withAlphaComponent(0.12)
      config.cornerStyle = .capsule
    }
    button.configuration = config
  }
}
