internal import CoreText
internal import Foundation
internal import UIKit

enum KitFonts {
  private static var registered = false

  static func register() {
    guard registered == false else { return }
    registered = true
    guard let url = Bundle.module.url(forResource: "Quando-Regular", withExtension: "ttf") else {
      return
    }
    var error: Unmanaged<CFError>?
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
  }

  static func hasFont(_ name: String) -> Bool {
    register()
    if UIFont(name: name, size: 17) != nil {
      return true
    }
    return UIFont.familyNames.contains { family in
      UIFont.fontNames(forFamilyName: family).contains { $0.localizedCaseInsensitiveContains(name) }
        || family.localizedCaseInsensitiveContains(name)
    }
  }

  static func quando(size: CGFloat) -> UIFont {
    register()
    return UIFont(name: "Quando-Regular", size: size)
      ?? UIFont(name: "Quando", size: size)
      ?? UIFont.systemFont(ofSize: size, weight: .regular)
  }
}
