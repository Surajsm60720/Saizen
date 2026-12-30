internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitLabel: HybridKitLabelSpec {
  typealias AllowedChildrenType = Never

  let label: UILabel
  var view: UIView { label }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  override init() throws {
    let label = UILabel()
    self.label = label
    layoutNode = LayoutNode(measure: { width, widthMode, height, heightMode in
      let available = KitMeasure.available(width: width, widthMode: widthMode, height: height, heightMode: heightMode)
      let size = label.sizeThatFits(available)
      return KitMeasure.fitting(size, width: width, widthMode: widthMode, height: height, heightMode: heightMode)
    })
    try super.init()
    label.numberOfLines = 0
    label.adjustsFontForContentSizeCategory = true
    label.textColor = .white
    applyFont()
  }

  var text: String = "" {
    didSet {
      label.text = text
      layoutNode.markDirty()
    }
  }

  var textStyle: TextStyleName = .body {
    didSet {
      applyFont()
      layoutNode.markDirty()
    }
  }

  var color: Double = 0xffffffff {
    didSet { label.textColor = (try? KitColor.uiColor(color)) ?? .white }
  }

  var textAlign: String = "start" {
    didSet {
      switch textAlign {
      case "center": label.textAlignment = .center
      case "end": label.textAlignment = .right
      default: label.textAlignment = .natural
      }
    }
  }

  var numberOfLines: Double = 0 {
    didSet {
      label.numberOfLines = Int(numberOfLines)
      layoutNode.markDirty()
    }
  }

  var displayFont: Bool = false {
    didSet {
      applyFont()
      layoutNode.markDirty()
    }
  }

  var fontWeight: String = "" {
    didSet {
      applyFont()
      layoutNode.markDirty()
    }
  }

  var fontSize: Double = 0 {
    didSet {
      applyFont()
      layoutNode.markDirty()
    }
  }

  private func applyFont() {
    label.font = KitType.font(style: textStyle, display: displayFont, weightName: fontWeight, size: fontSize)
    label.adjustsFontForContentSizeCategory = true
  }
}
