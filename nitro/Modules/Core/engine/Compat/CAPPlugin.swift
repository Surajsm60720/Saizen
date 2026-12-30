import Foundation
import UIKit

@objc open class CAPPlugin: NSObject {
  public weak var bridge: CAPBridgeProtocol?
  public var pluginId: String = ""
  public var pluginName: String = ""

  open func load() {}

  public func notifyListeners(_ eventName: String, data: [String: Any]?) {
    notifyListeners(eventName, data: data, retainUntilConsumed: false)
  }

  public func notifyListeners(_ eventName: String, data: [String: Any]?, retainUntilConsumed: Bool) {
    _ = retainUntilConsumed
    SaizenCoreBridge.emit(event: eventName, payload: data ?? [:])
  }
}
