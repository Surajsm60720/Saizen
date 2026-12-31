import Foundation
import Security

/// Tiny Keychain helper for OAuth tokens (personal-app scope).
public enum SaizenKeychain {
  private static let service = "app.saizen.auth"
  /// Stands for "nothing here". Keychain ignores an update to empty data.
  static let cleared = "-"

  private static func query(_ account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account
    ]
  }

  public static func set(_ value: String, account: String) -> Bool {
    setStatus(value, account: account) == errSecSuccess
  }

  @discardableResult
  public static func setStatus(_ value: String, account: String) -> OSStatus {
    // Survives app relaunch after device unlock; wiped only if the app is deleted.
    let values: [String: Any] = [
      kSecValueData as String: Data(value.utf8),
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    ]
    return quietly {
      // Update in place. On a Mac, a newer build may not delete an item an older build made.
      let status = SecItemUpdate(query(account) as CFDictionary, values as CFDictionary)
      guard status == errSecItemNotFound else { return status }
      return SecItemAdd(query(account).merging(values) { $1 } as CFDictionary, nil)
    }
  }

  public static func get(account: String) -> String? {
    var item = query(account)
    item[kSecReturnData as String] = true
    item[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: AnyObject?
    let status = quietly { SecItemCopyMatching(item as CFDictionary, &out) }
    guard status == errSecSuccess, let data = out as? Data,
          let value = String(data: data, encoding: .utf8), value != cleared else { return nil }
    return value
  }

  public static func delete(account: String) {
    let status = quietly { SecItemDelete(query(account) as CFDictionary) }
    // When the item can't be removed, leave nothing readable in it.
    if status != errSecSuccess, status != errSecItemNotFound { setStatus(cleared, account: account) }
  }

  #if os(macOS)
  private static let lock = NSLock()

  /// macOS asks for the login password when an item belongs to another build of the app. An item
  /// this build can't open counts as signed out, so nobody is asked for that password.
  private static func quietly(_ work: () -> OSStatus) -> OSStatus {
    lock.lock()
    defer { lock.unlock() }
    var allowed: DarwinBoolean = true
    SecKeychainGetUserInteractionAllowed(&allowed)
    SecKeychainSetUserInteractionAllowed(false)
    defer { SecKeychainSetUserInteractionAllowed(allowed.boolValue) }
    return work()
  }
  #else
  private static func quietly(_ work: () -> OSStatus) -> OSStatus { work() }
  #endif
}
