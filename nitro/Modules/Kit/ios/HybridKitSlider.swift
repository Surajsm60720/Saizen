internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitSlider: HybridKitSliderSpec {
  typealias AllowedChildrenType = Never

  let control: UISlider
  var view: UIView { control }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []
  private var storedValue: Double = 0

  override init() throws {
    let control = UISlider()
    self.control = control
    layoutNode = LayoutNode(measure: { width, widthMode, height, heightMode in
      let fitted = control.sizeThatFits(.zero)
      let size = CGSize(width: 200, height: max(fitted.height, 28))
      return KitMeasure.fitting(size, width: width, widthMode: widthMode, height: height, heightMode: heightMode)
    })
    try super.init()
    control.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      let next = self.snapped(Double(control.value))
      control.value = Float(next)
      self.storedValue = next
      self.value = next
      try? self.onValueChange?.callSync(next)
    }, for: .valueChanged)
    control.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      try? self.onSlidingComplete?.callSync(self.storedValue)
    }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
  }

  var value: Double = 0 {
    didSet {
      storedValue = value
      applyStoredValue()
    }
  }

  var minimumValue: Double = 0 {
    didSet {
      control.minimumValue = Float(minimumValue)
      applyStoredValue()
    }
  }

  var maximumValue: Double = 1 {
    didSet {
      control.maximumValue = Float(maximumValue)
      applyStoredValue()
    }
  }

  var stepValue: Double = 0

  var enabled: Bool = true {
    didSet { control.isEnabled = enabled }
  }

  var minimumTrackTintColor: Double = 0xe8c478ff {
    didSet { control.minimumTrackTintColor = try? KitColor.uiColor(minimumTrackTintColor) }
  }

  var onValueChange: (any Callback<Double, Void>)?
  var onSlidingComplete: (any Callback<Double, Void>)?

  private func applyStoredValue() {
    let clamped = min(max(storedValue, minimumValue), maximumValue)
    control.value = Float(snapped(clamped))
  }

  private func snapped(_ raw: Double) -> Double {
    guard stepValue > 0 else { return raw }
    let steps = ((raw - minimumValue) / stepValue).rounded()
    return min(max(minimumValue + steps * stepValue, minimumValue), maximumValue)
  }
}
