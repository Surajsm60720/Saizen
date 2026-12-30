import Foundation

enum JSONSanitize {
  static let isoFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
  }()

  static func isBooleanNumber(_ value: Any) -> Bool {
    guard let number = value as? NSNumber else { return false }
    return CFGetTypeID(number) == CFBooleanGetTypeID()
  }

  static func unwrap(_ value: Any) -> Any {
    let mirror = Mirror(reflecting: value)
    guard mirror.displayStyle == .optional else { return value }
    guard let child = mirror.children.first else { return NSNull() }
    return unwrap(child.value)
  }

  static func object(_ value: Any?) -> Any {
    guard let raw = value else { return NSNull() }
    let value = unwrap(raw)
    if value is NSNull { return NSNull() }
    if let string = value as? String { return string }
    // NSNumber must be classified before Bool: Swift bridges NSNumber(0)/NSNumber(1)
    // to Bool, which would otherwise turn JSON 0 and 1 into false and true.
    if let number = value as? NSNumber {
      if CFGetTypeID(number) == CFBooleanGetTypeID() {
        return number.boolValue
      }
      let double = number.doubleValue
      if double.isNaN || double.isInfinite { return NSNull() }
      return number
    }
    if let bool = value as? Bool { return bool }
    if let int = value as? Int { return int }
    if let double = value as? Double {
      if double.isNaN || double.isInfinite { return NSNull() }
      return double
    }
    if let float = value as? Float {
      if float.isNaN || float.isInfinite { return NSNull() }
      return float
    }
    if let date = value as? Date {
      return isoFormatter.string(from: date)
    }
    if let url = value as? URL {
      return url.absoluteString
    }
    if let dict = value as? [String: Any] {
      var out: [String: Any] = [:]
      for (key, nested) in dict {
        out[key] = object(nested)
      }
      return out
    }
    if let dict = value as? NSDictionary {
      var out: [String: Any] = [:]
      for (key, nested) in dict {
        guard let key = key as? String else { continue }
        out[key] = object(nested)
      }
      return out
    }
    if let array = value as? [Any] {
      return array.map { object($0) }
    }
    if let array = value as? NSArray {
      return array.map { object($0) }
    }
    return String(describing: value)
  }

  static func encode(_ value: Any) -> String {
    let sanitized = object(value)
    let root: Any
    if sanitized is [String: Any] || sanitized is [Any] {
      root = sanitized
    } else {
      root = ["value": sanitized]
    }
    guard JSONSerialization.isValidJSONObject(root),
          let data = try? JSONSerialization.data(withJSONObject: root, options: []),
          let text = String(data: data, encoding: .utf8)
    else {
      return "{}"
    }
    return text
  }

  static func parseObject(_ json: String) -> [String: Any] {
    let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return [:] }
    guard let data = trimmed.data(using: .utf8),
          let parsed = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    else {
      return [:]
    }
    return parsed as? [String: Any] ?? [:]
  }
}
