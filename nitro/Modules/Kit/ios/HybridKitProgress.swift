internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitProgress: HybridKitProgressSpec {
  typealias AllowedChildrenType = Never

  let control: UIProgressView
  var view: UIView { control }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  override init() throws {
    let control = UIProgressView(progressViewStyle: .default)
    self.control = control
    layoutNode = LayoutNode(measure: { width, widthMode, height, heightMode in
      let size = CGSize(width: 120, height: 4)
      return KitMeasure.fitting(size, width: width, widthMode: widthMode, height: height, heightMode: heightMode)
    })
    try super.init()
    control.layer.cornerRadius = 2
    control.clipsToBounds = true
  }

  var progress: Double = 0 {
    didSet { control.setProgress(Float(progress), animated: true) }
  }

  var tintColor: Double = 0xe8c478ff {
    didSet { control.progressTintColor = try? KitColor.uiColor(tintColor) }
  }

  var trackColor: Double = 0xffffff2e {
    didSet { control.trackTintColor = try? KitColor.uiColor(trackColor) }
  }
}
