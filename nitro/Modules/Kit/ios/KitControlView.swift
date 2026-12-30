internal import NitroLayout
internal import NitroUIRenderer
internal import UIKit

/// Shared measurement for intrinsic UIKit controls.
enum KitControlLayout {
  static func node(for control: UIView) -> LayoutNode {
    LayoutNode(measure: { width, widthMode, height, heightMode in
      let available = KitMeasure.available(width: width, widthMode: widthMode, height: height, heightMode: heightMode)
      let fitted = control.sizeThatFits(available)
      let size = CGSize(
        width: fitted.width > 0 ? fitted.width : control.intrinsicContentSize.width,
        height: fitted.height > 0 ? fitted.height : max(control.intrinsicContentSize.height, 32)
      )
      return KitMeasure.fitting(size, width: width, widthMode: widthMode, height: height, heightMode: heightMode)
    })
  }
}
