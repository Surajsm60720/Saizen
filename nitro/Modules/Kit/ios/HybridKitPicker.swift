internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitPicker: HybridKitPickerSpec {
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
    applyMenu()
  }

  var options: [String] = [] {
    didSet {
      applyMenu()
      layoutNode.markDirty()
    }
  }

  var selectedIndex: Double = 0 {
    didSet { applyMenu() }
  }

  var enabled: Bool = true {
    didSet { button.isEnabled = enabled }
  }

  var tintColor: Double = 0xebebf599 {
    didSet {
      button.tintColor = try? KitColor.uiColor(tintColor)
      applyMenu()
    }
  }

  var onChange: (any Callback<Double, Void>)?

  private func applyMenu() {
    let selected = Int(selectedIndex)
    let actions = options.enumerated().map { index, title in
      UIAction(title: title, state: index == selected ? .on : .off) { [weak self] _ in
        guard let self else { return }
        self.selectedIndex = Double(index)
        try? self.onChange?.callSync(Double(index))
      }
    }
    button.menu = UIMenu(children: actions)
    let title = options.indices.contains(selected) ? options[selected] : ""
    var config = UIButton.Configuration.plain()
    config.title = title
    config.image = UIImage(systemName: "chevron.up.chevron.down")
    config.imagePlacement = .trailing
    config.imagePadding = 6
    config.baseForegroundColor = button.tintColor
    button.configuration = config
  }
}
