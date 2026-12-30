internal import UIKit

enum KitGlassSupport {
  static let isSupported: Bool = {
    if #available(iOS 26.0, *) {
      return true
    }
    return false
  }()
}
