import UIKit

final class SaizenBridge: CAPBridgeProtocol {
  static let shared = SaizenBridge()

  var viewController: UIViewController? {
    SaizenPresenter.topmost()
  }
}
