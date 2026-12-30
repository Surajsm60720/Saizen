internal import NitroLayout
internal import UIKit

enum KitMeasure {
  static func fitting(
    _ size: CGSize,
    width: Float,
    widthMode: NLConstraintMode,
    height: Float,
    heightMode: NLConstraintMode
  ) -> NLSize {
    var measuredWidth = Float(size.width)
    var measuredHeight = Float(size.height)
    if widthMode == NLMeasureExactly {
      measuredWidth = width
    } else if widthMode == NLMeasureAtMost {
      measuredWidth = min(measuredWidth, width)
    }
    if heightMode == NLMeasureExactly {
      measuredHeight = height
    } else if heightMode == NLMeasureAtMost {
      measuredHeight = min(measuredHeight, height)
    }
    return NLSize(width: measuredWidth, height: measuredHeight)
  }

  static func available(width: Float, widthMode: NLConstraintMode, height: Float, heightMode: NLConstraintMode) -> CGSize {
    let availableWidth = widthMode == NLMeasureUndefined ? CGFloat.greatestFiniteMagnitude : CGFloat(width)
    let availableHeight = heightMode == NLMeasureUndefined ? CGFloat.greatestFiniteMagnitude : CGFloat(height)
    return CGSize(width: availableWidth, height: availableHeight)
  }
}
