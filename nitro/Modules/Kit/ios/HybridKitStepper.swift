internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitStepper: HybridKitStepperSpec {
  typealias AllowedChildrenType = Never

  let control: UIStepper
  var view: UIView { control }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []
  private var storedValue: Double = 0

  override init() throws {
    let control = UIStepper()
    self.control = control
    layoutNode = KitControlLayout.node(for: control)
    try super.init()
    control.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      self.storedValue = control.value
      self.value = control.value
      try? self.onValueChange?.callSync(control.value)
    }, for: .valueChanged)
  }

  var value: Double = 0 {
    didSet {
      storedValue = value
      applyStoredValue()
    }
  }

  var minimumValue: Double = 0 {
    didSet {
      control.minimumValue = minimumValue
      applyStoredValue()
    }
  }

  var maximumValue: Double = 100 {
    didSet {
      control.maximumValue = maximumValue
      applyStoredValue()
    }
  }

  var stepValue: Double = 1 {
    didSet { control.stepValue = stepValue }
  }

  var enabled: Bool = true {
    didSet { control.isEnabled = enabled }
  }

  var tintColor: Double = 0xe8c478ff {
    didSet { control.tintColor = try? KitColor.uiColor(tintColor) }
  }

  var onValueChange: (any Callback<Double, Void>)?

  private func applyStoredValue() {
    control.value = min(max(storedValue, minimumValue), maximumValue)
  }
}
