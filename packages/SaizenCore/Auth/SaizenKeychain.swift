import Foundation
import Security

/// Tiny Keychain helper for OAuth tokens (personal-app scope).
public enum SaizenKeychain {
  private static let service = "app.saizen.auth"
  /// Stands for "nothing here". Keychain ignores an update to empty data.
  static let cleared = "-"

  private static func query(_ account: String, _ service: String = service) -> [String: Any] {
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
      var status = errSecItemNotFound
      for service in services {
        let item = query(account, service)
        // A Mac lets this build overwrite an item that only an older build can read, and the value
        // is lost. Such an item is removed, or left alone and the next name is used.
        let (found, _) = read(item)
        if found == errSecSuccess {
          status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
        } else {
          if found != errSecItemNotFound { SecItemDelete(item as CFDictionary) }
          status = SecItemAdd(item.merging(values) { $1 }.merging(access) { $1 } as CFDictionary, nil)
        }
        if status == errSecSuccess, read(item).1 == value { return status }
        if status == errSecSuccess { status = errSecAuthFailed }
      }
      return status
    }
  }

  public static func get(account: String) -> String? {
    quietly {
      for service in services {
        if let value = read(query(account, service)).1, value != cleared { return value }
      }
      return nil
    }
  }

  private static func read(_ item: [String: Any]) -> (OSStatus, String?) {
    let wanted = item.merging([kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]) { $1 }
    var out: AnyObject?
    let status = SecItemCopyMatching(wanted as CFDictionary, &out)
    return (status, (out as? Data).flatMap { String(data: $0, encoding: .utf8) })
  }

  public static func delete(account: String) {
    quietly {
      for service in services {
        let item = query(account, service)
        let status = SecItemDelete(item as CFDictionary)
        // When the item can't be removed, leave nothing readable in it.
        if status != errSecSuccess, status != errSecItemNotFound {
          SecItemUpdate(item as CFDictionary, [kSecValueData as String: Data(cleared.utf8)] as CFDictionary)
        }
      }
    }
  }

  #if os(macOS)
  private static let lock = NSLock()
  /// The first name can be taken by an item that this build can neither read nor remove.
  private static let services = [service] + (2...6).map { "\(service).\($0)" }

  /// Lets every build signed by the same team open the item. macOS still keeps other teams' apps out.
  /// The default allows only the app that saved it, which has locked later builds out.
  private static var access: [String: Any] {
    var access: SecAccess?
    guard SecAccessCreate(service as CFString, nil, &access) == errSecSuccess, let access,
          let rules = SecAccessCopyMatchingACLList(access, kSecACLAuthorizationDecrypt) as? [SecACL] else { return [:] }
    for rule in rules { SecACLSetContents(rule, nil, service as CFString, []) }
    return [kSecAttrAccess as String: access]
  }

  /// macOS asks for the login password when an item belongs to another build of the app. An item
  /// this build can't open counts as signed out, so nobody is asked for that password.
  @discardableResult
  private static func quietly<T>(_ work: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    var allowed: DarwinBoolean = true
    SecKeychainGetUserInteractionAllowed(&allowed)
    SecKeychainSetUserInteractionAllowed(false)
    defer { SecKeychainSetUserInteractionAllowed(allowed.boolValue) }
    return work()
  }
  #else
  private static let services = [service]
  private static let access: [String: Any] = [:]

  @discardableResult
  private static func quietly<T>(_ work: () -> T) -> T { work() }
  #endif
}
