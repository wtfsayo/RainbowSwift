// Port of src/features/cash/services/cashSignInService.ts
import Foundation

// Port of src/features/cash/services/cashSignInService.ts:21-89.
@MainActor
final class CashAuthentication {
  static let shared = CashAuthentication()
  enum AuthenticationError: Error { case noAccount }
  private let client = CashUserClient()
  private let passkeys = CashPasskeys()
  private var pending: Task<String, Error>?

  func accessToken() async throws -> String {
    if let token = CashAccountStore.shared.cachedAccessToken { return token }
    if let pending { return try await pending.value }
    let task = Task { @MainActor in
      guard let userID = CashAccountStore.shared.userID else { throw AuthenticationError.noAccount }
      let challenge = try await client.startLogin(userID: userID)
      let assertion = try await passkeys.assertion(optionsJSON: challenge.publicKeyOptionsJson)
      let login = try await client.finishLogin(challenge: challenge, assertionJSON: assertion)
      CashAccountStore.shared.setUserID(login.userId)
      let credential = try await client.finalizeAuth(login: login)
      CashAccountStore.shared.setToken(credential)
      return credential.token
    }
    pending = task
    defer { pending = nil }
    return try await task.value
  }
  func signIn(nationalNumber: String) async throws {
    let challenge = try await client.startLogin(nationalNumber: nationalNumber)
    let assertion = try await passkeys.assertion(optionsJSON: challenge.publicKeyOptionsJson)
    let login = try await client.finishLogin(challenge: challenge, assertionJSON: assertion)
    CashAccountStore.shared.setUserID(login.userId)
    let credential = try await client.finalizeAuth(login: login)
    CashAccountStore.shared.setToken(credential)
  }
}
