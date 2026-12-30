import Foundation

@objc public class CAPPluginCall: NSObject {
  public let callbackId: String
  public let methodName: String
  public let options: [String: Any]

  private let lock = NSLock()
  private var settled = false
  private let onResolve: (Any) -> Void
  private let onReject: (String) -> Void

  init(
    callbackId: String,
    methodName: String,
    options: [String: Any],
    onResolve: @escaping (Any) -> Void,
    onReject: @escaping (String) -> Void
  ) {
    self.callbackId = callbackId
    self.methodName = methodName
    self.options = options
    self.onResolve = onResolve
    self.onReject = onReject
    super.init()
  }

  public func resolve() {
    settleResolve([:] as [String: Any])
  }

  public func resolve(_ data: PluginCallResultData = [:]) {
    settleResolve(data)
  }

  public func reject(
    _ message: String,
    _ code: String? = nil,
    _ error: Error? = nil,
    _ data: PluginCallResultData? = nil
  ) {
    _ = code
    _ = error
    _ = data
    settleReject(message)
  }

  public func unimplemented(_ message: String = "not implemented") {
    settleReject(message)
  }

  public func unavailable(_ message: String = "not available") {
    settleReject(message)
  }

  private func settleResolve(_ data: Any) {
    lock.lock()
    if settled {
      lock.unlock()
      return
    }
    settled = true
    lock.unlock()
    onResolve(data)
  }

  private func settleReject(_ message: String) {
    lock.lock()
    if settled {
      lock.unlock()
      return
    }
    settled = true
    lock.unlock()
    onReject(message)
  }

  public func getString(_ key: String) -> String? {
    options[key] as? String
  }

  public func getString(_ key: String, _ defaultValue: String) -> String {
    getString(key) ?? defaultValue
  }

  public func getBool(_ key: String) -> Bool? {
    guard let value = options[key], !(value is NSNull) else { return nil }
    let unwrapped = JSONSanitize.unwrap(value)
    // Capacitor Swift is `as? Bool`. JSONSerialization stores booleans as CFBoolean.
    // Numeric NSNumber 0/1 must not count as booleans.
    if JSONSanitize.isBooleanNumber(unwrapped) {
      return (unwrapped as? NSNumber)?.boolValue
    }
    if unwrapped is NSNumber { return nil }
    return unwrapped as? Bool
  }

  public func getBool(_ key: String, _ defaultValue: Bool) -> Bool {
    getBool(key) ?? defaultValue
  }

  public func getInt(_ key: String) -> Int? {
    guard let value = options[key], !(value is NSNull) else { return nil }
    let unwrapped = JSONSanitize.unwrap(value)
    // Capacitor Swift is `as? Int`. CFBoolean must not become 0/1.
    if JSONSanitize.isBooleanNumber(unwrapped) { return nil }
    if let int = unwrapped as? Int { return int }
    if let number = unwrapped as? NSNumber { return number.intValue }
    if let double = unwrapped as? Double { return Int(double) }
    return nil
  }

  public func getInt(_ key: String, _ defaultValue: Int) -> Int {
    getInt(key) ?? defaultValue
  }

  public func getFloat(_ key: String) -> Float? {
    if let value = options[key] as? Float { return value }
    if let value = options[key] as? Double { return Float(value) }
    if let number = options[key] as? NSNumber { return number.floatValue }
    return nil
  }

  public func getDouble(_ key: String) -> Double? {
    guard let value = options[key], !(value is NSNull) else { return nil }
    let unwrapped = JSONSanitize.unwrap(value)
    if JSONSanitize.isBooleanNumber(unwrapped) { return nil }
    if let double = unwrapped as? Double { return double }
    if let number = unwrapped as? NSNumber { return number.doubleValue }
    if let int = unwrapped as? Int { return Double(int) }
    return nil
  }

  public func getDouble(_ key: String, _ defaultValue: Double) -> Double {
    getDouble(key) ?? defaultValue
  }

  public func getDate(_ key: String) -> Date? {
    if let iso = options[key] as? String {
      return JSONSanitize.isoFormatter.date(from: iso)
    }
    return options[key] as? Date
  }

  public func getArray(_ key: String) -> JSArray? {
    options[key] as? [Any] ?? (options[key] as? NSArray).map { $0 as [AnyObject] as [Any] }
  }

  public func getArray(_ key: String, _ defaultValue: JSArray) -> JSArray {
    getArray(key) ?? defaultValue
  }

  public func getArray<T>(_ key: String, _ ofType: T.Type) -> [T]? {
    guard let array = getArray(key) else { return nil }
    if let typed = array as? [T] { return typed }
    var out: [T] = []
    out.reserveCapacity(array.count)
    for item in array {
      if let value = item as? T {
        out.append(value)
        continue
      }
      if T.self == Int.self, let number = item as? NSNumber, let cast = number.intValue as? T {
        out.append(cast)
        continue
      }
      if T.self == Double.self, let number = item as? NSNumber, let cast = number.doubleValue as? T {
        out.append(cast)
        continue
      }
      if T.self == Bool.self, let number = item as? NSNumber, let cast = number.boolValue as? T {
        out.append(cast)
        continue
      }
      if T.self == String.self, let number = item as? NSNumber, let cast = number.stringValue as? T {
        out.append(cast)
        continue
      }
      return nil
    }
    return out
  }

  public func getObject(_ key: String) -> JSObject? {
    if let dict = options[key] as? [String: Any] { return dict }
    if let dict = options[key] as? NSDictionary {
      var out: [String: Any] = [:]
      for (k, v) in dict {
        if let key = k as? String { out[key] = v }
      }
      return out
    }
    return nil
  }

  public func getObject(_ key: String, _ defaultValue: JSObject) -> JSObject {
    getObject(key) ?? defaultValue
  }
}
