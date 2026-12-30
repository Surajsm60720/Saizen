internal import UIKit

enum KitType {
  static func uiStyle(_ name: TextStyleName) -> UIFont.TextStyle {
    switch name {
    case .largetitle: return .largeTitle
    case .title: return .title1
    case .title2: return .title2
    case .headline: return .headline
    case .body: return .body
    case .subhead: return .subheadline
    case .footnote: return .footnote
    case .caption: return .caption1
    case .display: return .largeTitle
    }
  }

  static func defaultSize(_ name: TextStyleName) -> CGFloat {
    switch name {
    case .largetitle: return 34
    case .title: return 28
    case .title2: return 22
    case .headline: return 17
    case .body: return 17
    case .subhead: return 15
    case .footnote: return 13
    case .caption: return 13
    case .display: return 34
    }
  }

  static func weight(_ name: TextStyleName) -> UIFont.Weight {
    switch name {
    case .largetitle, .title, .title2: return .bold
    case .headline: return .semibold
    case .body, .subhead, .footnote, .caption, .display: return .regular
    }
  }

  static func parseWeight(_ name: String, fallback: UIFont.Weight) -> UIFont.Weight {
    switch name {
    case "regular": return .regular
    case "medium": return .medium
    case "semibold": return .semibold
    case "bold": return .bold
    case "heavy": return .heavy
    default: return fallback
    }
  }

  static func font(style: TextStyleName, display: Bool, weightName: String = "", size: Double = 0) -> UIFont {
    let base = size > 0 ? CGFloat(size) : defaultSize(style)
    if display || style == .display {
      let quando = KitFonts.quando(size: base)
      return UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: quando)
    }
    let resolved = parseWeight(weightName, fallback: weight(style))
    let system = UIFont.systemFont(ofSize: base, weight: resolved)
    return UIFontMetrics(forTextStyle: uiStyle(style)).scaledFont(for: system)
  }

  static func scaledSize(style: TextStyleName, baseSize: Double) -> Double {
    let font = UIFont.systemFont(ofSize: CGFloat(baseSize), weight: weight(style))
    return Double(UIFontMetrics(forTextStyle: uiStyle(style)).scaledValue(for: font.pointSize))
  }
}
