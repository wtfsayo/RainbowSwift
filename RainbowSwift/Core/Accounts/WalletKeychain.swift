import Foundation
import LocalAuthentication
import Security

enum WalletKeychain {
  static func save(_ payload: String, for id: UUID, service: String) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: id.uuidString,
    ]
    let data = Data(payload.utf8)
    let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if status == errSecItemNotFound {
      var attributes = query
      attributes[kSecValueData as String] = data
      // keychain.ts:486-501 + RNKeychainManager.m:226-245 require user presence and a device passcode.
      var authError: NSError?
      guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) else {
        throw authError ?? WalletError.keychain
      }
      var accessError: Unmanaged<CFError>?
      guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .userPresence, &accessError) else {
        throw WalletError.keychain
      }
      attributes[kSecAttrAccessControl as String] = access
      guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw WalletError.keychain }
    } else if status != errSecSuccess {
      throw WalletError.keychain
    }
  }

  static func load(for id: UUID, service: String, context: LAContext?) throws -> String {
    var query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: id.uuidString,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    if let context { query[kSecUseAuthenticationContext as String] = context }
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    // keychain.ts:251-256 treats an explicit user cancellation separately from authentication failures.
    if status == errSecUserCanceled { throw CancellationError() }
    guard status == errSecSuccess,
          let data = result as? Data, let payload = String(data: data, encoding: .utf8) else { throw WalletError.keychain }
    return payload
  }

  static func remove(for id: UUID, service: String) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: id.uuidString,
    ]
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw WalletError.keychain }
  }

  /// Never shows Face ID/passcode: the item is protected by `.userPresence`, so the lookup forbids interaction and
  /// treats "authentication required" as present (react-native-keychain `has` uses kSecUseAuthenticationUIFail the same way).
  static func contains(for id: UUID, service: String) throws -> Bool {
    let context = LAContext()
    context.interactionNotAllowed = true
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: id.uuidString,
      kSecReturnAttributes as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
      kSecUseAuthenticationContext as String: context,
    ]
    switch SecItemCopyMatching(query as CFDictionary, nil) {
    case errSecSuccess, errSecInteractionNotAllowed: return true
    case errSecItemNotFound: return false
    default: throw WalletError.keychain
    }
  }
}
