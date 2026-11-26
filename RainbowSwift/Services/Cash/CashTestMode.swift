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
}
