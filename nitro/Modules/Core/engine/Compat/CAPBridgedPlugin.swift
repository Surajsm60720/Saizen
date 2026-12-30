import Foundation

public protocol CAPBridgedPlugin: AnyObject {
  var identifier: String { get }
  var jsName: String { get }
  var pluginMethods: [CAPPluginMethod] { get }
}

extension CAPBridgedPlugin {
  func method(named name: String) -> CAPPluginMethod? {
    pluginMethods.first { $0.name == name }
  }
}
