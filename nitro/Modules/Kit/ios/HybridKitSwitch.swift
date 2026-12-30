internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitSwitch: HybridKitSwitchSpec {
  typealias AllowedChildrenType = Never

  let control: UISwitch
  var view: UIView { control }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  override init() throws {
    let control = UISwitch()
    self.control = control
    layoutNode = KitControlLayout.node(for: control)
    try super.init()
    control.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      self.value = control.isOn
      try? self.onValueChange?.callSync(control.isOn)
    }, for: .valueChanged)
  }

  var value: Bool = false {
    didSet {
      if control.isOn != value {
        control.setOn(value, animated: true)
      }
    }
  }

  var enabled: Bool = true {
    didSet { control.isEnabled = enabled }
  }

  var tintColor: Double = 0xe8c478ff {
    didSet { control.onTintColor = (try? KitColor.uiColor(tintColor)) ?? .systemYellow }
  }

  var accessibilityLabelText: String = "" {
    didSet { control.accessibilityLabel = accessibilityLabelText }
  }

  var onValueChange: (any Callback<Bool, Void>)?
}
