internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitSegmentedControl: HybridKitSegmentedControlSpec {
  typealias AllowedChildrenType = Never

  let control: UISegmentedControl
  var view: UIView { control }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  override init() throws {
    let control = UISegmentedControl()
    self.control = control
    layoutNode = KitControlLayout.node(for: control)
    try super.init()
    control.selectedSegmentTintColor = UIColor.white.withAlphaComponent(0.18)
    control.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
    control.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
    control.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      let index = Double(control.selectedSegmentIndex)
      self.selectedIndex = index
      try? self.onChange?.callSync(index)
    }, for: .valueChanged)
  }

  var segments: [String] = [] {
    didSet {
      control.removeAllSegments()
      for (index, title) in segments.enumerated() {
        control.insertSegment(withTitle: title, at: index, animated: false)
      }
      control.selectedSegmentIndex = Int(selectedIndex)
      layoutNode.markDirty()
    }
  }

  var selectedIndex: Double = 0 {
    didSet {
      let index = Int(selectedIndex)
      if control.selectedSegmentIndex != index {
        control.selectedSegmentIndex = index
      }
    }
  }

  var enabled: Bool = true {
    didSet { control.isEnabled = enabled }
  }

  var tintColor: Double = 0xe8c478ff {
    didSet {
      // Keep the system neutral selection; ignore accent tint.
      control.selectedSegmentTintColor = UIColor.white.withAlphaComponent(0.18)
    }
  }

  var onChange: (any Callback<Double, Void>)?
}
