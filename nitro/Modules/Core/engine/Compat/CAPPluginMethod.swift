import Foundation

@objc public class CAPPluginMethod: NSObject {
  public let name: String
  public let returnType: String

  public init(name: String, returnType: String) {
    self.name = name
    self.returnType = returnType
    super.init()
  }
}
