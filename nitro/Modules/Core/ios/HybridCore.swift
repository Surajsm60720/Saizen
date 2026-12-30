internal import Foundation
internal import NitroModules
internal import SaizenEngine

final class HybridCore: HybridCoreSpec {
  override init() throws {
    try super.init()
    SaizenCoreBridge.start()
  }

  func invoke(plugin: String, method: String, argsJson: String) throws -> any Promise<String> {
    return Promise_swift__String.async {
      try await SaizenCoreBridge.invoke(plugin: plugin, method: method, argsJson: argsJson)
    }
  }

  func setEventHandler(handler: any Callback<(String, String), Void>) throws {
    SaizenCoreBridge.setEventHandler { event, payload in
      handler.callAndForget(event, payload)
    }
  }

  func randomHex(bytes: Double) throws -> String {
    return try SaizenCoreBridge.randomHex(bytes: bytes)
  }
}
