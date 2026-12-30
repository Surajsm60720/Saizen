internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitSpinner: HybridKitSpinnerSpec {
  typealias AllowedChildrenType = Never

  let control: UIActivityIndicatorView
  var view: UIView { control }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  override init() throws {
    let control = UIActivityIndicatorView(style: .medium)
    self.control = control
    layoutNode = KitControlLayout.node(for: control)
    try super.init()
    control.hidesWhenStopped = false
    control.startAnimating()
  }

  var animating: Bool = true {
    didSet {
      if animating {
        control.startAnimating()
      } else {
        control.stopAnimating()
      }
    }
  }

  var color: Double = 0xffffffff {
    didSet { control.color = (try? KitColor.uiColor(color)) ?? .white }
  }
}
