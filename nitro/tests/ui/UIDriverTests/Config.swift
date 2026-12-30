import Foundation

struct DriverConfig {
  var bundleId: String
  var scriptPath: String
  var outDir: String
  var defaultTimeout: TimeInterval

  static let configPath = "/tmp/saizen-uidriver.json"

  static func load() throws -> DriverConfig {
    let env = ProcessInfo.processInfo.environment
    func envValue(_ key: String) -> String? {
      let value = env[key] ?? env["TEST_RUNNER_\(key)"]
      guard let value, !value.isEmpty else { return nil }
      return value
    }
    if let bundleId = envValue("UIDRIVER_BUNDLE_ID"),
       let scriptPath = envValue("UIDRIVER_SCRIPT"),
       let outDir = envValue("UIDRIVER_OUT") {
      return DriverConfig(
        bundleId: bundleId,
        scriptPath: scriptPath,
        outDir: outDir,
        defaultTimeout: TimeInterval(envValue("UIDRIVER_TIMEOUT") ?? "") ?? 8
      )
    }

    let url = URL(fileURLWithPath: configPath)
    let data = try Data(contentsOf: url)
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw DriverError("Config at \(configPath) is not a JSON object")
    }
    guard let bundleId = json["bundleId"] as? String, !bundleId.isEmpty else {
      throw DriverError("Config missing bundleId")
    }
    guard let scriptPath = json["scriptPath"] as? String, !scriptPath.isEmpty else {
      throw DriverError("Config missing scriptPath")
    }
    guard let outDir = json["outDir"] as? String, !outDir.isEmpty else {
      throw DriverError("Config missing outDir")
    }
    let timeout = (json["timeout"] as? Double) ?? 8
    return DriverConfig(bundleId: bundleId, scriptPath: scriptPath, outDir: outDir, defaultTimeout: timeout)
  }
}

struct DriverError: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}
