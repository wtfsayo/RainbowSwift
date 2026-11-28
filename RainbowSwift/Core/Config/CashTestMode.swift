// Port of src/features/cash/services/userClient.ts
import Foundation

// Port of the IS_TESTING-only branches in src/features/cash/services/{userClient,rampClient,cashPasskeyService}.ts.
enum CashTestMode {
  static var enabled: Bool {
    #if DEBUG
    AppEnvironment.isTest
    #else
    false
    #endif
  }

  // src/features/cash/utils/mockCashTransactionByHash.ts:30-84
  static func transactionStatus(hash: String) async throws -> String? {
    guard enabled, hash.hasPrefix("mock-tx-") else { return nil }
    try await Task.sleep(for: .seconds(5))
    return "confirmed"
  }
}
